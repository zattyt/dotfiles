# Ares Quickstart

These are **first-boot scripts for a fresh Ubuntu Desktop installation**. They set up a personal development workstation, lab packages and a GNOME desktop. Run them manually after signing in to Ubuntu for the first time.

Target Ubuntu Desktop 26.04 LTS with GNOME Shell 50 on ARM64 or x86-64. Use the normal desktop account with sudo access and an internet connection. Close Obsidian before starting. If this is a VM, take a clean snapshot first.

## Quick install

On a fresh Ubuntu Desktop VM, open a GNOME terminal and run as your regular user (without sudo):

```bash
curl -fsSL https://raw.githubusercontent.com/zattyt/dotfiles/main/ares-quickstart/bootstrap.sh | bash
```

The bootstrap installs missing Git/GitHub CLI prerequisites, clones the selected branch into `~/dotfiles`, and signs in to GitHub if authentication is needed for the private personal-design submodule. Use a GitHub account with access to that repository. It then runs `setup.sh` in the permanent checkout. Existing matching checkouts are reused without pulling or switching branches; unrelated directories are rejected. Reboot manually when setup completes.

If curl is missing, install it first with `sudo apt-get update && sudo apt-get install -y curl`. Only run the bootstrap from a branch you trust. To review the script before running it:

```bash
curl -fsSL https://raw.githubusercontent.com/zattyt/dotfiles/main/ares-quickstart/bootstrap.sh -o bootstrap.sh
less bootstrap.sh
bash bootstrap.sh
```

To pass options to the one-command installer, use `| bash -s --` followed by the options. Use `--dir PATH` for a different permanent checkout, `--ref BRANCH` to select a different branch, or `--with-preview` to display desktop settings before applying them.

## Manual setup

Use these alternatives if you already have a checkout or want to run the installers individually.

### Setup from an existing checkout

After cloning the repository into a permanent location, run:

```bash
cd ~/dotfiles
bash ares-quickstart/setup.sh
```

The setup script initializes the private personal-design submodule if needed, sets the checkout paths, and runs the workstation installer, remaining lab packages and desktop styling in order. It stops on the first failed installer. Pass `--with-preview` to display the desktop settings immediately before applying them. Reboot manually when setup completes.

If you need more control, use the individual steps below instead of running `setup.sh`.

### 1. Prepare the checkout

Keep the dotfiles checkout in a permanent location. The installer links configuration files into it. The private personal-design submodule supplies the wallpaper and Obsidian snippets, so Git needs access to both repositories.

If you already have the checkout, skip the clone and run the remaining steps from its root.

```bash
sudo apt-get update
sudo apt-get install -y git
git clone https://github.com/zattyt/dotfiles.git ~/dotfiles
cd ~/dotfiles
git submodule update --init -- personal-design
```

### 2. Install the workstation

From the repository root, run the following commands in the same terminal. The `--all` option runs the workstation's base and dotfiles steps once each.

```bash
export DOTFILES_DIR="$PWD"
export PERSONAL_DESIGN_DIR="$PWD/personal-design"
bash ares-quickstart/install-ubuntu-workstation.sh --all
```

The workstation enables `docker.socket` and disables automatic startup of `docker.service`. It disables automatic startup of `containerd.service` only when that service was absent before installation. These settings take effect on reboot. Docker can still start when a client connects.

### 3. Install the remaining lab packages

```bash
bash ares-quickstart/install_packages.sh --all
```

Run this after the workstation installer. It installs the remaining packages and Firefox customization without repeating the shared runtime, compiler, CLI or dotfiles installation. Use `--help` to see the individual profiles if you only want a subset. The old `--dotfiles` option is a no-op; that work belongs to Step 2. Docker's boot policy remains under the workstation script's control. Docker may start when requested during installation.

Full runs checkpoint each stage in `~/.local/state/ares/lab-next-stage` (or `$XDG_STATE_HOME`). After an interrupted full run, use:

```bash
bash ares-quickstart/install_packages.sh --resume
```

For an installation interrupted before checkpointing was introduced, choose the first unfinished stage explicitly. For example, if the core OSCP packages were installed but the Ruby gem step failed:

```bash
bash ares-quickstart/install_packages.sh --resume-from oscp-ruby --plan
bash ares-quickstart/install_packages.sh --resume-from oscp-ruby
```

This skips the earlier stages and continues through the remaining ones. A future failure records the current stage; retry it with `--resume`. The failed stage itself may repeat work. Independent profiles such as `--desktop-apps` or `--browser` do not change a saved full-run checkpoint.

For existing installations that already have the legacy BloodHound.py collector, migrate without resetting the checkpoint:

```bash
pipx install bloodhound-ce
pipx uninstall bloodhound
```

Fresh installations use `bloodhound-ce-python`, the collector for BloodHound CE.

The BloodHound CE desktop entry appears in **Ares > System** (or search for BloodHound CE). Clicking it starts the existing Compose stack, waits for the local web interface and opens Firefox at `http://127.0.0.1:8080`. It does not change Docker startup policy. The containers keep running after Firefox closes; use `bhce down` to stop them and `bhce pass` to retrieve the initial password. For an existing installation, register the launcher alone without reinstalling packages or starting containers:

```bash
bash ares-quickstart/bloodhound/install-launcher.sh
```

If the entry does not appear immediately, reopen the Ares menu or sign out and back in. Launcher errors are recorded in `${XDG_STATE_HOME:-$HOME/.local/state}/ares/bloodhound-launch.log`.

Architecture-specific exception: Donut's upstream native build links an x86-64 library, so the installer skips it on arm64 and Ares Doctor reports it as not applicable. This does not affect the amd64 installation.

Install only the new desktop packages with `bash ares-quickstart/install_packages.sh --desktop-apps`. This includes Tree-sitter CLI 0.26.1+ and native 1Password.

### 4. Preview the desktop settings

```bash
bash ares-quickstart/style-ubuntu.sh --preview
```

This preview makes no desktop changes. Step 2 has already installed the workstation packages.

### 5. Apply the desktop settings

```bash
bash ares-quickstart/style-ubuntu.sh
```

The styling script sets up Files, Olympus and the startup artwork automatically. The helpers in the subdirectories do not need a separate first-boot run.

### 6. Reboot and verify

Reboot the guest and sign in. Olympus should open once. Launch Neovim from Ghostty while online to initialize plugins, then confirm Obsidian opens `~/Documents/localVault`. Ubuntu tmux 3.6 uses a temporary Yazi window instead of a floating pane; the shared config retains floating panes on tmux 3.7+. The package installer installs Tree-sitter CLI 0.26.1 or newer, plus native 1Password (signed APT repository on AMD64; vendor-signed tarball on ARM64). ARM64 tarball installs do not receive APT-managed updates. Sign in manually after setup. The Ares Firefox homepage is installed under `~/Documents/Ares/Firefox/home.html` to allow access from the confined Firefox Snap.

Run the read-only post-install audit from the repository root, as your normal desktop user:

```bash
bash ares-quickstart/ares-doctor.sh
```

The doctor checks the workstation packages and PATH, dotfile links and shell plugin revisions, login shell and Docker socket policy, Obsidian vault registration, GNOME assets and preferences, startup theme, Olympus, and lab package/file presence. It supports both ARM64 and AMD64. It does not install, repair, download, start applications, contact Docker, or require sudo. A missing required check produces `FAIL` and exit status 1; `WARN` indicates a default preference, optional dependency, or session discrepancy; `SKIP` indicates a manual or non-applicable check. Exit status 0 means no required checks failed, not that all apps have been functionally tested. Run from a GNOME terminal after reboot for the live desktop checks. Check boot/login rendering, window management, and first-time Neovim plugin initialization manually.

## Firefox homepage and bookmarks

The local Ares dashboard has six resource categories, an offline link search (press `/` to focus), and an optional Last Train banner from the personal-design checkout. Edit [homepage/resources.json](homepage/resources.json) to curate its links and icon-only toolbar; the full named collection, excluding the toolbar's quick-access URLs, goes into the regular bookmarks menu. Legacy Kali bookmarks also go into the menu. Firefox may show generic icons until the corresponding sites have been visited.

On a fresh install, `--all` creates this configuration. For an existing browser that already has the earlier policy-generated bookmarks, Firefox matches them by URL and won't relocate them merely because the policy has changed. Run:

```bash
bash ares-quickstart/install_packages.sh --reset-browser-bookmarks
```

The reset asks for confirmation. Before confirming, move any manually added bookmarks out of old policy-created folders (or export a bookmark backup), because Firefox may remove those folders. It does not edit profile files directly. Fully quit and reopen Firefox once, then run:

```bash
bash ares-quickstart/install_packages.sh --browser
```

Restart Firefox once more. The toolbar shows eight unnamed quick links, and the menu contains the named categories. The new page keeps the same 54 resources as the original Xen dashboard; CyberChef uses its public website rather than Xen's lab-specific local file.

## What changes

| Script | Scope |
| --- | --- |
| [bootstrap.sh](bootstrap.sh) | Downloadable entry point; prepares the permanent checkout, authenticates for the private submodule when needed, and launches setup. |
| [setup.sh](setup.sh) | First-boot entry point; runs the three installers in order and stops on failure. |
| [install-ubuntu-workstation.sh](install-ubuntu-workstation.sh) | `--base` installs compilers, runtimes and Docker. `--dotfiles` installs command-line dependencies and fonts. `--all` runs both in order. |
| [install_packages.sh](install_packages.sh) | Installs additional lab packages, desktop applications and Firefox customization; supports checkpointed resume. Requires the workstation setup first. Does not change Docker's startup policy. |
| [ares-doctor.sh](ares-doctor.sh) | Read-only post-install verification and diagnostic summary. Does not install or change settings. |
| [style-ubuntu.sh](style-ubuntu.sh) | Installs desktop dependencies, links personal configs, sets Ghostty as the terminal and Zsh as the login shell, installs pinned shell plugins, and configures the local Obsidian vault. Applies dark mode, Fastfetch artwork, wallpaper, a GNOME launcher and window tiling. |

The base step adds your account to the Docker group, which grants root-level access. The scripts download third-party releases and run upstream installers. Review them before running, especially on an existing machine. Replaced user configuration files may be moved under `~/.local/state/last-train/backups/`.

## Kali-compatible wordlists

The lab installer populates `/usr/share/wordlists` with RockYou (both compressed and decompressed), SecLists, DirB, DirBuster, DNSMap, FastTrack and Fern's bundled wordlist. It also recreates Kali-style links for Nmap, John, Metasploit, SQLMap and other tool-specific lists when the corresponding files exist. Missing optional tool data is not installed as a binary package.

Install or refresh missing wordlists independently from the repository root:

```bash
bash ares-quickstart/wordlists/install.sh
```

The helper copies wordlist data from the official Kali packaging sources and preserves existing custom lists. It does not add Kali APT repositories or run package maintainer scripts.

## Optional wireless source builds

The wireless package profile installs Kismet from its signed official Ubuntu 26.04 release repository and uses `iw` rather than legacy `wireless-tools`. Kismet may ask about capture privileges during installation.

Asleap and hostapd-wpe are not in the Ubuntu archive. These separate native package builders use pinned packaging source tags in a disposable Ubuntu 26.04 Docker container. They build for your existing guest architecture, leave development dependencies inside the container, and do not add Kali APT repositories.

To build and install the packages locally, run these from the repository root after the workstation setup:

```bash
bash ares-quickstart/wireless/build-asleap.sh --install
bash ares-quickstart/wireless/build-hostapd-wpe.sh --install
```

Omit `--install` to build only. Package artifacts and logs are retained under `~/.local/state/ares/wireless-builds/` (or the configured XDG state directory). The hostapd-wpe build includes a separately packaged legacy SSL runtime dependency and does not replace Ubuntu's system OpenSSL. Review and use these packages only in the isolated lab VM. The build wrappers are opt-in and not yet tested on a live VM.

## Olympus

Olympus is the GTK4 and libadwaita control center for Ares. The styling script installs its dependencies, launcher and one-time welcome entry. Keep the checkout at its current location. The launcher uses the code in [olympus](olympus/) directly. Closing Olympus leaves no background process.

On an existing Ares installation, update the checkout, then run the following from the repository root. Include any custom desktop options again. This command reapplies the desktop preset and registers Olympus. It skips provisioning the shell and vault and leaves boot and login artwork alone.

```bash
bash ares-quickstart/style-ubuntu.sh --desktop-only
```

Sign out and back in. Home opens once on the next login. After that, search for **Olympus** in Applications or press **Super + Alt + A**. Click the Olympus title to return Home, **Ctrl + K** to search and **Ctrl + Enter** to apply.

- **Home** shows your selected scene, settings categories and a shortcut reference.
- **Appearance, Desktop, Windows and Terminal** share a preview. Try wallpapers, accents, panel layouts, window gaps, borders, terminal colors, opacity and Fastfetch portraits. The preview uses sample resource values. Dark mode controls the system preference. Olympus keeps its dark theme. GNOME uses the closest supported system accent.
- **Files** manages the Ares bookmark, menu and folder icon sets and switches between list and icon views.
- **Startup** opens the existing setup or recovery helper in Ghostty for approval. Boot, login and avatar changes run together, separately from profile changes.
- **Maintenance** imports and exports JSON profiles, refreshes wallpaper images from the local personal-design checkout, and lists backups. Profile imports and resets are staged for review. Use **Discard** to cancel pending edits.

### Profiles and recovery

Defaults live in [defaults.json](olympus/defaults.json). The active profile is `~/.config/ares/profile.json`. Applying changes backs up the previous profile to `~/.config/ares/backups/`. Select a prior profile in Maintenance and apply to restore it. Profiles store preference values, not wallpaper binaries, secrets, system boot files or a copy of your dotfiles. Startup uses its own recovery procedure below.

Olympus manages the choices recorded in its profile. Editing settings outside the app can leave the recorded values out of sync. Re-running the styling script initializes a profile for the selected preset and keeps a backup of any different previous profile. The Last Train preset provides the local Ghostty wrapper needed for terminal overrides. Sign out and back in after Shell or Files changes and reopen Ghostty for its changes.

Run the isolated profile tests with `/usr/bin/python3 -B ares-quickstart/olympus/test_model.py`. The tests use temporary files.

## Ares machine defaults

- **Hostname** — Both `--base` and `--all` set the Ubuntu hostname to `ares` and update the local hostname entry in `/etc/hosts`. Append `--keep-hostname` to retain the current name, for example if both VMs share a network.
- **Guest integration** — The base script detects VMware, VirtualBox, KVM, QEMU and Apple virtualization. It requests available guest packages for the detected platform. Parallels uses its host-provided Tools installer. Clipboard sharing, display resizing, GPU acceleration and scaling depend on the VM backend and host settings. Ares leaves display scaling and host sharing permissions alone.
- **Performance** — Ares disables desktop animations and enables Docker socket activation. On a fresh install, Docker and its containerd dependency wait for a client after reboot. The installer leaves an existing containerd service's boot policy alone. Running workloads are never stopped by the configuration step. The first Docker request can start the daemon, which may stay running afterward.
- **Dock** — Ghostty, Firefox, Obsidian, Files and Settings are pinned in that order when their desktop entries exist. The dock uses Papirus Dark and auto-hides on the left.
- **Scrolling** — Mouse and touchpad both default to natural scrolling. Pass `--mouse-scroll traditional --touchpad-scroll natural` to the styling script for a conventional wheel and Mac-like trackpad. Either flag accepts `keep` to leave that device unchanged.
- **Wallpapers** — Open Settings → Appearance for Last Train, Ferry Lights and Winter Bell, including both ultrawide variants. Pass `--refresh` to the styling script to refresh all five cached images. Reopen Settings if the list was already open.

## Boot, sign-in and lock screen

The full styling command runs [startup/setup.sh](startup/setup.sh) automatically. Keep the `startup/`, `shell/`, `files/` and `olympus/` directories beside the styling script. Use `--skip-startup` to leave Plymouth, GDM and the account picture alone. Switching styles with `--desktop-only` also skips these system changes.

- **Boot** uses the Fractured Portrait. Sixteen bands align with Plymouth progress, the eye brightens at the end and the bar tracks progress. The theme supports boot messages, questions and masked password prompts. Ubuntu must have graphical splash enabled. Fast VMs may show only the last frames.
- **Sign-in** uses the same portrait to the right of GDM’s centered controls, a coral focus outline and the Medallion account picture. Boot and sign-in themes apply system-wide. The avatar applies to the installing user. Automatic login bypasses the greeter.
- **Lock** uses GNOME 50’s native blur and large clock over the active wallpaper, which defaults to Last Train. Changing the wallpaper changes the lock background too. Press Super + L to check it. Lock timing and authentication rules stay unchanged.

The helper builds a separate resource from Ubuntu Yaru’s GDM theme, registers both themes with Ubuntu alternatives and rebuilds existing boot images. It saves the original selections and account picture under `/var/lib/ares-startup`. Reboot after successful setup. If Yaru receives an update, rerun the startup command to rebuild from the updated theme.

To apply just the startup artwork to an existing Ares installation, run this from the repository root.

```bash
bash ares-quickstart/startup/setup.sh apply
```

To restore just the previous boot and sign-in themes and avatar, use the following command as the original desktop user. If needed, switch to a text console with Ctrl + Alt + F3, sign in and change to the checkout first.

```bash
bash ares-quickstart/startup/setup.sh undo
```

If a boot image rebuild fails, check the rollback output and resolve the error before rebooting. Undo leaves the inactive theme files and installed dependencies on disk.

## Desktop presets

Last Train is the default. Use `carbonfox` or `kanagawa` for the other presets. After the full setup, switch styles from the repository root without repeating shell or vault setup.

```bash
bash ares-quickstart/style-ubuntu.sh --desktop-only --identity last-train
bash ares-quickstart/style-ubuntu.sh --shortcuts
```

Sign out and back in to reload the extension. Use Super + / for the launcher and Super + T to toggle tiling. Close the focused window with **Alt + Shift + Q** or **Alt + F4**; Super + Q is avoided because macOS can intercept Command + Q and quit the entire VM application.

### Last Train panel

Last Train groups the launcher and five numbered workspaces, the calendar clock and the system controls into three compact panels with 1px coral borders. Click a workspace number to switch. Super still opens the GNOME overview. Quick Settings keeps its native controls. Transient notification banners use the system clock format while calendar history keeps relative times.

The right panel samples the guest’s CPU and memory every three seconds. Memory is displayed in GiB, using total minus available memory. At widths below 1120 logical pixels the tiling button hides. Below 1060 the meters hide and stop sampling. Below 800 the workspace strip hides too. Keyboard shortcuts remain available.

To update an existing Last Train setup, run the desktop-only command above and sign out and back in. Include any custom wallpaper, gap or scrolling options again. Other presets keep their original panel.

### Fastfetch artwork

The Fallen God portrait is independent of the wallpaper. Keep the startup directory beside both scripts. They share a compact Fractured Portrait header in interactive terminals and number the setup stages for the selected options. Set `NO_COLOR=1` to skip the header.

| Option | Artwork | Size in cells |
| --- | --- | --- |
| `--logo fracture` | Fractured Portrait (default) | 48 × 24 |
| `--logo marble` | Original shaded portrait | 46 × 23 |
| `--logo compact` | Simplified icon for split panes | 32 × 16 |
| `--logo etch` | Colored ASCII portrait | 58 × 29 |
| `--logo scene` | Original scene from the selected desktop preset | Varies |

Pass the option to `style-ubuntu.sh` during setup. The script reapplies the desktop settings even with `--desktop-only`, so include any custom desktop options again when rerunning it.

## Ares applications

Click the **Ares** Medallion in the top left or press **Super + A** to open the two-pane browser. Categories and counts come from visible desktop entries on this machine. A terminal app can appear under both Terminal and its primary category. Programs without desktop entries stay in the shell.

| Action | Shortcut |
| --- | --- |
| Search across categories | Start typing |
| Change category | Tab or Shift + Tab |
| Select an app or change pages | Up / Down or Page Up / Page Down |
| Cycle All, GUI and CLI | Ctrl + G or expand Type |
| Star or unstar the selected app | Ctrl + D |
| Launch or dismiss | Enter or Escape |
| Open the existing quick launcher | Super + / |

Favorites start with the dock pins. The first star change creates a separate list and leaves the dock untouched. Recent remembers up to 12 distinct apps opened through this browser. Use **Clear** in Recent to remove the list. Both lists stay in local GNOME settings when switching presets.

On a stock installation the GNOME app grid moves to **Super + Shift + A**. The installer preserves other custom grid bindings. To return the grid shortcut to its default after disabling the extension, use `gsettings reset org.gnome.shell.keybindings toggle-application-view` or use the broader restore below.

The browser uses the active desktop icon theme for applications. [Phosphor Regular](https://github.com/phosphor-icons/core) category icons and their MIT license are included in the styling script.

## Files and right-click actions

The styling script sets Nautilus to a compact list sorted by name with Size and Modified columns. The desktop-only command also installs this profile. It uses native GNOME controls and the active GTK theme. Sign out and back in after setup so Files loads its Python extension.

Home stays in the native sidebar. Ares keeps existing bookmarks and custom icons. It adds missing bookmarks for the folders below and assigns Papirus icons in the file view. The sidebar may use symbolic icons. Existing projects and repositories stay in place.

| Folder | Icon |
| --- | --- |
| Documents | Blue documents |
| Downloads | Green download |
| ~/Projects | Orange code |
| dotfiles checkout | Red GitHub |
| ~/Documents/localVault | Violet notes |
| Screenshots under Pictures | Teal pictures |

Right-click a local folder or its background for **Open in Ghostty**. **Open in Neovim** opens one file or folder in Ghostty. **Copy Absolute Path** supports multiple selections, one path per line.

The **Ares** submenu offers Copy Filename, Create Markdown Note, Open in Obsidian, Calculate SHA-256 and Compress to Archive according to the selection. New notes open in Neovim as `Untitled.md` with a number appended if needed. Obsidian opens Markdown files by absolute path and requires a vault it can access. SHA-256 runs in the background and copies the result. Compression uses the built-in Files dialog. Remote locations retain the stock menu.

Undo restores saved view preferences, removes Ares-added bookmarks and clears unchanged Ares icons. It removes the installed menu provider if unmodified and keeps created folders and notes.

## Recovery

Disable the custom GNOME extension from a terminal if it interferes with the desktop.

```bash
gnome-extensions disable last-train@zattyt.local
```

Run `bash ares-quickstart/style-ubuntu.sh --undo` to remove the Olympus launcher and welcome entry and restore saved GNOME preferences, the previous boot and login themes and the account picture. Add `--skip-startup` to restore only the GNOME preferences. This leaves the hostname, Docker policy, installed software, login shell, dotfile links, generated files and vault data in place. To return the entire VM to its first-boot state, restore your snapshot.
