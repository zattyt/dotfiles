# Ubuntu 26.04 compatibility audit

Audit date: 2027-01-01. Scope: Ares Quickstart's bootstrap, workstation, lab, desktop, and startup installers for Ubuntu 26.04 (Resolute) on Debian architectures `amd64` (x86-64) and `arm64`. This is a package and release metadata check, not an end-to-end installation test.

## Ubuntu package availability

Checked the official Ubuntu binary package indexes for both architectures, including main, restricted, universe and multiverse, plus updates and security indexes.

| Package or group | Result |
| --- | --- |
| FreeRDP | Selects the available X11 package, preferring `freerdp-x11` on 26.04. |
| DNS utilities | Use canonical `bind9-dnsutils`; the older `dnsutils` name is a virtual package. |
| 7-Zip | Use canonical `7zip`; it provides the older `p7zip-full` name. |
| `gcc-multilib` | amd64 only; already gated by architecture. |
| VirtualBox guest packages | Not published for arm64; already guarded by package availability and VM detection. |
| `kismet`, `hostapd-wpe`, `asleap`, `wireless-tools` | Absent from the Ubuntu archive. Kismet uses its signed vendor repository, the two source builds are separate opt-in steps, and `iw` replaces `wireless-tools`. |
| Other explicit Ubuntu package names in the scripts | Present for both architectures in the checked indexes. Package presence does not guarantee dependency resolution or runtime behavior. |

Official index locations: [amd64](https://archive.ubuntu.com/ubuntu/dists/resolute/) and [arm64](https://ports.ubuntu.com/ubuntu-ports/dists/resolute/).

## Download and architecture corrections

- LazyGit and Go Mono Nerd Font resolve current release assets; font cache refresh is scoped to the installed directory.
- Burp now selects the current unified Desktop installer by host architecture. Both endpoints returned version 2026.12.4 during the audit. The installation uses console mode so the user can choose Community Edition when prompted; console behavior is not yet tested on the VM. An older Community install does not suppress this upgrade. A completion marker avoids re-running the installer on every setup retry.
- Host-native release assets and updated archive names were corrected where the lab script used obsolete filenames or AMD64-only host downloads. Existing AMD64 transfer artifacts remain target-specific.
- Two lab Python package names returned HTTP 404 on PyPI; their source repositories were verified and used instead. The old MANSPIDER PyPI name has no distribution files. Its current upstream documents a Git-based installation and uses the distribution name `man-spider`.
- The upstream Kali Firefox policy URL returned 404; the script already provides its built-in bookmarks fallback.

Checked GitHub release metadata for the existing direct release assets and availability of the existing GitHub clone repositories. The workstation release assets for Neovim, yq, LazyGit, Delta and k9s are published for both architectures. Go Mono and Bibata are architecture-independent assets. Direct Google Fonts and workstation installer URLs responded successfully. The existing Go module paths resolved on the Go module proxy.

## Wireless package sources

- [Kismet's official package repository](https://kismetwireless.net/packages/) publishes Ubuntu 26.04 packages for AMD64 and ARM64. The wireless profile invokes `wireless/install-kismet.sh`. The repository signature and package version 2026-10-R1 were verified for both architectures. The signing key is pinned to the primary fingerprint observed from the vendor's HTTPS key URL; key rotations require review.
- The [asleap](https://www.kali.org/tools/asleap/) and [hostapd-wpe](https://www.kali.org/tools/hostapd-wpe/) build wrappers use pinned Kali packaging source tags in an Ubuntu 26.04 container on the host architecture. No Kali APT source is added. Build-only is the default; pass `--install` to install the generated native .deb files. The hostapd-wpe build also builds its separate legacy SSL dependency; only the runtime library is exported alongside hostapd-wpe. Ubuntu's system OpenSSL is not replaced. Neither source build has been run through on either architecture.
- The existing `iw` package replaces obsolete `wireless-tools`.

The two builds are intentionally separate from first boot so compiler or legacy dependency failures do not block the desktop setup. See the README for commands.

## Added applications

- `bloodyAD` uses the verified PyPI distribution (published universal wheel).
- `bloodhound` already installs the `bloodhound-python` CLI. No duplicate package is necessary.
- `nxcspray` is installed from NTHSec's GitHub project, alongside the existing NetExec installation. The shell script is syntax-checked before installing it on PATH.

## Kali wordlist layout

Verified the current Kali `wordlists` package's source manifest and direct raw-data URLs for the bundled lists. The data-only helper installs the standard lists and adds tool-specific links only where installed data exists. Existing lists are not replaced. The Kali APT repository is not added.

## Still requires a live VM test

- Actual APT dependency solving and installation, particularly third-party APT repositories.
- Python dependency resolution and native extensions on the Ubuntu 26.04 interpreter, Ruby gems, Cargo/Go builds and upstream installers.
- Docker Compose image architecture support, GUI installer behavior, and wireless hardware availability.
- Private design submodule permissions, asset availability and full GNOME/Plymouth/Obsidian configuration.

Do not treat a successful metadata lookup as proof that the tool runs. Re-run the audit when upstream packages or release archives change.
