#!/usr/bin/env bash
# Read-only post-install audit. Run as the GNOME desktop user, not root.
set -eu
exec /usr/bin/python3 -B - "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)" "$@" <<'PY'
import argparse
import ast
import grp
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
from urllib.parse import unquote, urlparse
import xml.etree.ElementTree as ET

repo = Path(sys.argv[1])
parser = argparse.ArgumentParser(prog="ares-doctor.sh",
    description="Read-only Ares first-boot audit; exit 1 for failed checks, 0 otherwise.")
parser.parse_args(sys.argv[2:])
if os.getuid() == 0:
    sys.exit("Run as your normal GNOME desktop user, not sudo.")
home = Path.home()
config = Path(os.getenv("XDG_CONFIG_HOME") or home / ".config")
data = Path(os.getenv("XDG_DATA_HOME") or home / ".local/share")
state = Path(os.getenv("XDG_STATE_HOME") or home / ".local/state")
login_path = os.environ.get("PATH", "")
extra = [home / ".local/bin", home / "go/bin", home / ".cargo/bin", Path("/opt/nvim/bin")]
search_path = os.pathsep.join([login_path, *map(str, extra)])
counts = dict(PASS=0, FAIL=0, WARN=0, SKIP=0)


def report(status, name, detail=""):
    counts[status] += 1
    print(f"[{status}] {name}" + (f": {detail}" if detail else ""), flush=True)


def check(ok, name, detail="", optional=False):
    report("PASS" if ok else ("WARN" if optional else "FAIL"), name, detail)
    return ok


def section(name):
    print(f"\n--- {name} ---", flush=True)


def cmd(*args):
    try:
        p = subprocess.run(list(map(str, args)), capture_output=True, text=True,
                           timeout=12, check=False)
        return p.returncode, p.stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        return 127, ""


def read_json(path):
    try:
        obj = json.loads(path.read_text())
        return obj if isinstance(obj, dict) else {}
    except (OSError, ValueError):
        return {}


def file(path, label=None, optional=False):
    path = Path(path)
    return check(path.is_file() and path.stat().st_size > 0, label or str(path),
                 str(path), optional)


def link(path, target, label):
    check(path.is_symlink() and path.exists() and path.resolve() == target.resolve(),
          label, str(path))


def commands(label, names, optional=False):
    missing, off_path = [], []
    for name in names.split():
        alternatives = name.split("|")
        if not any(shutil.which(n, path=search_path) for n in alternatives):
            missing.append(name)
        elif not any(shutil.which(n, path=login_path) for n in alternatives):
            off_path.append(name)
    check(not missing, label, "missing: " + ", ".join(missing) if missing else "all found", optional)
    if off_path:
        report("WARN", label + " PATH", "installed outside current PATH: " + ", ".join(off_path))


def installed(pkg):
    code, value = cmd("dpkg-query", "-W", "-f=${Status}", pkg)
    return code == 0 and value == "install ok installed"


def packages(label, names, optional=False):
    missing = [p for p in names.split() if not installed(p)]
    check(not missing, label, "missing: " + ", ".join(missing) if missing else "all installed", optional)


def gs(schema, key):
    code, value = cmd("gsettings", "get", schema, key)
    return value if code == 0 else None


def setting(schema, key, expected, label=None):
    value = gs(schema, key)
    check(value == expected, label or key, f"{value or 'unavailable'} (expected {expected})", optional=True)


def service(unit, action, expected, optional=False):
    code, value = cmd("systemctl", action, unit)
    check(value in expected, unit + " " + action, value or "unavailable", optional)


print("Ares Doctor | read-only post-install audit")
section("System and workstation")
os_release = Path("/etc/os-release").read_text() if Path("/etc/os-release").is_file() else ""
check(bool(re.search(r'^ID="?ubuntu"?$', os_release, re.M) and
           re.search(r'^VERSION_ID="?26\.04"?$', os_release, re.M)), "Ubuntu 26.04")
_, arch = cmd("dpkg", "--print-architecture")
check(arch in ("amd64", "arm64"), "Supported architecture", arch)
_, hostname = cmd("hostname")
check(hostname == "ares", "Default hostname", hostname, optional=True)
_, shell = cmd("getent", "passwd", str(os.getuid()))
check(shell.rsplit(":", 1)[-1].endswith("/zsh"), "Zsh login shell", shell.rsplit(":", 1)[-1] if shell else "unknown")
packages("Base APT packages", "git curl wget zsh tmux jq ca-certificates gnupg lsb-release openssh-client rlwrap wl-clipboard xdg-utils unzip 7zip python3 python3-pip python3-venv pipx golang ruby-full nodejs npm default-jdk docker.io docker-compose-v2 build-essential mingw-w64 nasm gdb cmake libgtest-dev shellcheck stow fzf fd-find ripgrep bat zoxide btop fastfetch ghostty")
if arch == "amd64":
    packages("x86 multilib", "gcc-multilib")
else:
    report("SKIP", "x86 multilib", "not applicable on this architecture")
manifest = read_json(repo / "dependencies.json")
if isinstance(manifest.get("commands"), str):
    commands("Dotfiles CLI dependencies", manifest["commands"])
else:
    report("FAIL", "Dotfiles dependency manifest", "missing or invalid")
commands("Additional workstation CLI", "cargo cargo-binstall rustc k9s")
nvim = shutil.which("nvim", path=search_path)
code, version = cmd(nvim, "--version") if nvim else (1, "")
m = re.search(r"NVIM v(\d+)\.(\d+)", version)
check(code == 0 and m and tuple(map(int, m.groups())) >= (0, 12), "Neovim 0.12+", version.splitlines()[0] if version else "not available")
service("docker.socket", "is-enabled", {"enabled"})
service("docker.socket", "is-active", {"active"})
service("docker.service", "is-enabled", {"disabled", "static"}, True)
service("containerd.service", "is-enabled", {"disabled", "static"}, True)
try:
    docker_gid = grp.getgrnam("docker").gr_gid
    check(docker_gid in os.getgroups() or docker_gid == os.getgid(), "Docker group in current session",
          "membership checked against current process groups")
except KeyError:
    report("FAIL", "Docker group", "not found")
report("SKIP", "Docker workloads", "not queried: contacting Docker can start the socket-activated daemon")
_, vm = cmd("systemd-detect-virt", "--vm")
guest = {"vmware": "open-vm-tools-desktop", "oracle": "virtualbox-guest-utils virtualbox-guest-x11",
         "kvm": "spice-vdagent qemu-guest-agent", "qemu": "spice-vdagent qemu-guest-agent",
         "apple": "spice-vdagent qemu-guest-agent"}
if vm in guest:
    packages(vm + " guest integration", guest[vm], True)
else:
    report("SKIP", "Guest integration", vm or "unknown; Parallels Tools are host-managed")

tree_sitter = shutil.which("tree-sitter", path=search_path)
code, ts_version = cmd(tree_sitter, "--version") if tree_sitter else (1, "")
ts_match = re.search(r"tree-sitter (\d+)\.(\d+)\.(\d+)", ts_version)
check(code == 0 and ts_match and tuple(map(int, ts_match.groups())) >= (0, 26, 1), "Tree-sitter CLI 0.26.1+", ts_version or "not installed")

section("Configuration and shell")
linux = repo / "cachy/workstation"
link(home / ".zshrc", linux / ".zshrc", "Zsh config")
link(home / ".tmux.conf", linux / ".tmux.conf", "tmux config")
link(config / "nvim", repo / "shared/nvim", "Neovim config")
link(config / "workstation-nvim", repo / "shared/nvim", "Workstation Neovim config")
link(home / ".config/zain-workstation/starship.toml",
     linux / ".config/zain-workstation/starship.toml", "Starship config")
ghost = config / "ghostty/config.ghostty"
source = linux / ".config/ghostty/config.ghostty"
wrapper = config / "ghostty/last-train.ghostty"
if ghost.is_symlink() and ghost.resolve() == wrapper.resolve():
    file(wrapper, "Ghostty Ares wrapper")
    link(config / "ghostty/last-train-base.ghostty", source, "Ghostty base config")
    file(config / "ghostty/last-train.css", "Ghostty border stylesheet")
else:
    link(ghost, source, "Ghostty config")
for f in ("xdg-terminals.list", "ubuntu-xdg-terminals.list", "gnome-xdg-terminals.list"):
    try:
        first = (config / f).read_text().splitlines()[0]
    except (OSError, IndexError):
        first = ""
    check("ghostty" in first.lower(), f, first or "missing")
plugin_root = home / ".local/share/zain-workstation/zinit"
for name, revision in manifest.get("plugins", {}).items():
    path = plugin_root / ("zinit.git" if name == "zdharma-continuum/zinit" else "plugins/" + name.replace("/", "---"))
    code, actual = cmd("git", "-C", path, "rev-parse", "HEAD") if path.is_dir() else (1, "")
    if code != 0:
        report("FAIL", "Shell plugin " + name, "checkout missing")
    else:
        check(actual == revision, "Shell plugin " + name, "pinned revision" if actual == revision else "different revision", True)
report("SKIP", "Neovim plugin runtime", "launch Neovim normally to initialize and check plugins; doctor does not start it")

section("Desktop applications and vault")
check(bool(shutil.which("1password", path=search_path)), "1Password native application",
      "not checking account sign-in or vault contents")

native = shutil.which("obsidian", path=search_path)
flat, _ = cmd("flatpak", "info", "md.obsidian.Obsidian")
if native:
    registry = home / "snap/obsidian/current/.config/obsidian/obsidian.json" if "/snap/" in native else config / "obsidian/obsidian.json"
    report("PASS", "Obsidian", "native installation")
elif flat == 0:
    registry = home / ".var/app/md.obsidian.Obsidian/config/obsidian/obsidian.json"
    report("PASS", "Obsidian", "Flatpak installed")
else:
    registry = None
    report("FAIL", "Obsidian", "no native or Flatpak installation detected")
vault = home / "Documents/localVault"
check(vault.is_dir(), "Local vault", str(vault))
if registry:
    vaults = read_json(registry).get("vaults", {})
    check(isinstance(vaults, dict) and any(isinstance(v, dict) and v.get("path") == str(vault) for v in vaults.values()),
          "Vault registration", str(registry))
appearance = read_json(vault / ".obsidian/appearance.json")
check(bool(appearance), "Vault appearance config")
check(appearance.get("cssTheme") == "Ayu Dark", "Obsidian default theme", str(appearance.get("cssTheme", "missing")), True)
for item in ("manifest.json", "theme.css"):
    file(vault / ".obsidian/themes/Ayu Dark" / item, "Ayu Dark " + item)
snippets = repo / "personal-design/obsidian/snippets"
expected = {p.stem for p in snippets.glob("*.css")} - {"Workspace-Explorer", "Workspace-Palette-Switcher-Search"}
check(bool(expected), "Personal design snippet sources", str(snippets))
if expected:
    missing = sorted(n for n in expected if not (vault / ".obsidian/snippets" / (n + ".css")).is_file())
    check(not missing, "Vault CSS snippets", "missing: " + ", ".join(missing) if missing else f"{len(expected)} present")
    disabled = sorted(expected - set(appearance.get("enabledCssSnippets") or []))
    check(not disabled, "Default snippets enabled", ", ".join(disabled) if disabled else "all enabled", True)
file(vault / ".obsidian/app.json", "Vault editor config")

section("GNOME, appearance and startup")
_, version = cmd("gnome-shell", "--version")
check(bool(re.search(r"\b50\b", version)), "GNOME Shell 50", version or "not found")
session = "gnome" in os.getenv("XDG_CURRENT_DESKTOP", "").lower() and bool(os.getenv("DBUS_SESSION_BUS_ADDRESS"))
check(session, "GNOME desktop session", "signed in" if session else "run in a signed-in desktop terminal", True)
extension = "last-train@zattyt.local"
ext = data / "gnome-shell/extensions" / extension
for f in ("metadata.json", "extension.js", "stylesheet.css", "schemas/gschemas.compiled"):
    file(ext / f, "Ares extension " + f)
if session:
    setting("org.gnome.desktop.interface", "color-scheme", "'prefer-dark'", "Dark mode")
    setting("org.gnome.desktop.interface", "icon-theme", "'Papirus-Dark'", "Icon theme")
    setting("org.gnome.desktop.interface", "cursor-theme", "'Bibata-Modern-Classic'", "Cursor theme")
    setting("org.gnome.desktop.interface", "enable-animations", "false", "Animations disabled")
    setting("org.gnome.shell", "disable-user-extensions", "false", "User extensions enabled")
    enabled = gs("org.gnome.shell", "enabled-extensions") or ""
    check(extension in enabled, "Ares extension enabled", optional=True)
    code, info = cmd("gnome-extensions", "info", extension)
    check(code == 0 and bool(re.search(r"State:\s+(ACTIVE|ENABLED)", info, re.I)), "Ares extension loaded",
          "inspect Extensions if not active", True)
    close_keys = gs("org.gnome.desktop.wm.keybindings", "close") or ""
    check("<Alt><Shift>q" in close_keys or "<Shift><Alt>q" in close_keys, "Guest-safe close shortcut", close_keys, True)
    dock_schema = "org.gnome.shell.extensions.dash-to-dock"
    setting(dock_schema, "autohide", "true", "Dock autohide")
    setting(dock_schema, "require-pressure-to-show", "false", "Dock hover without pressure")
    favorites = gs("org.gnome.shell", "favorite-apps") or ""
    check(all(any(t in favorites.lower() for t in group) for group in
              (("ghostty",), ("firefox",), ("obsidian",), ("nautilus",), ("settings", "control-center"))),
          "Default dock favorites", favorites or "unavailable", True)
    wallpaper = gs("org.gnome.desktop.background", "picture-uri-dark") or ""
    try:
        uri = urlparse(ast.literal_eval(wallpaper))
        exists = uri.scheme == "file" and Path(unquote(uri.path)).is_file()
    except (ValueError, SyntaxError, TypeError):
        exists = False
    check(exists, "Active dark wallpaper file", optional=True)
else:
    report("SKIP", "Live GNOME preferences", "GNOME session unavailable")
_, font_output = cmd("fc-list", "--format=%{family}\\n")
families = {s.strip() for line in font_output.splitlines() for s in line.split(",")}
for family in ("Inter", "STIX Two Text", "GoMono Nerd Font Mono"):
    check(family in families, "Font " + family)
check(any((p / "Papirus-Dark/index.theme").is_file() for p in
          (data / "icons", home / ".icons", Path("/usr/share/icons"))), "Papirus Dark assets")
check(any((p / "Bibata-Modern-Classic/cursors/left_ptr").is_file() for p in
          (data / "icons", home / ".icons", Path("/usr/share/icons"))), "Bibata cursor assets")
catalog = data / "gnome-background-properties/ares.xml"
try:
    wallpapers = ET.parse(catalog).findall("wallpaper/filename")
    check(len(wallpapers) == 5 and all(p.text and Path(p.text).is_file() for p in wallpapers),
          "Ares wallpaper catalog", f"{len(wallpapers)} entries")
except (OSError, ET.ParseError):
    report("FAIL", "Ares wallpaper catalog", "missing or invalid")
fast = read_json(config / "fastfetch/config.jsonc")
logo = fast.get("logo", {}).get("source", "") if isinstance(fast.get("logo"), dict) else ""
check(bool(logo) and Path(logo).is_file(), "Custom Fastfetch artwork")
file(data / "applications/io.github.zattyt.Olympus.desktop", "Olympus launcher")
check(bool(read_json(config / "ares/profile.json")), "Olympus profile")
file(state / "last-train/original.json", "GNOME settings backup")
file("/usr/share/plymouth/themes/ares/ares.plymouth", "Ares Plymouth theme")
check(Path("/var/lib/ares-startup/active").is_file(), "Ares startup installation marker", optional=True)
chosen = Path("/usr/share/plymouth/themes/default.plymouth")
check(chosen.exists() and chosen.resolve() == Path("/usr/share/plymouth/themes/ares/ares.plymouth").resolve(),
      "Selected Plymouth theme", str(chosen.resolve()), True)
report("SKIP", "Visual boot, login and lock screen", "verify by looking at the VM; files alone cannot prove rendering")
report("SKIP", "Window tiling, launcher and Files interactions", "verify manually in GNOME")

section("Lab package inventory (presence only)")
packages("Lab APT packages", "openvpn socat netcat-traditional proxychains4 sshuttle nmap masscan wireshark tshark tcpdump smbclient ldap-utils snmp bind9-dnsutils nikto sqlmap hydra john hashcat gobuster")
check(any(installed(p) for p in ("freerdp3-x11", "freerdp2-x11", "freerdp-x11")), "FreeRDP X11 package")
packages("Wireless APT packages (availability varies)", "aircrack-ng hcxdumptool hcxtools macchanger reaver iw kismet", True)
commands("Lab CLI inventory", "msfconsole searchsploit ffuf feroxbuster ligolo-proxy chisel certipy bloodhound-ce-python coercer bloodyAD|bloodyad nxc nxcspray evil-winrm wpscan bhce subfinder httpx katana nuclei hakoriginfinder cloudfox azurehound frida jadx jadx-gui")
if arch == "amd64":
    commands("Donut CLI", "donut")
elif arch == "arm64":
    report("SKIP", "Donut CLI", "upstream native build requires amd64")
commands("Additional Python/reversing CLI", "checksec objection", True)
pipx_roots = [Path(os.getenv("PIPX_HOME") or data / "pipx"), home / ".local/pipx"]
for pkg in ("impacket", "certipy-ad", "bloodhound-ce", "coercer", "bloodyad", "man-spider",
            "netexec", "enum4linux-ng", "badsecrets", "schemathesis", "clairvoyance",
            "pacu", "pwntools", "frida-tools", "objection"):
    found = any(p.is_dir() and any(v.name.lower() == pkg and
                (v / "pipx_metadata.json").is_file() for v in p.iterdir())
                for p in [r / "venvs" for r in pipx_roots])
    check(found, "pipx " + pkg, optional=pkg in ("pwntools", "frida-tools", "objection"))
for name in ("exploitdb", "Responder", "krbrelayx", "SSRFmap", "phpggc", "H2SpaceX", "gato-x", "pwndbg"):
    check((Path("/opt/tools") / name / ".git").exists(), "Local repository " + name)
if arch == "amd64":
    check((Path("/opt/tools") / "donut" / ".git").exists(), "Local repository donut")
check(Path("/opt/tools/.burp-desktop-installed").is_file(), "Burp installer completion marker")
file("/opt/tools/bloodhound-ce/docker-compose.yml", "BloodHound compose file")
file(data / "applications/io.github.zattyt.Ares.BloodHound.desktop", "BloodHound CE desktop launcher")
check(os.access(home / ".local/bin/ares-bloodhound", os.X_OK), "BloodHound CE launcher executable")
policy_path = Path("/etc/firefox/policies/policies.json")
file(policy_path, "Firefox policy file")
policy = read_json(policy_path)
try:
    homepage = urlparse(policy["policies"]["Homepage"]["URL"])
    local_page = Path(unquote(homepage.path))
    relative = local_page.relative_to(home)
    page_ok = homepage.scheme == "file" and local_page.is_file() and not any(
        part.startswith(".") for part in relative.parts)
except (KeyError, TypeError, ValueError):
    page_ok = False
check(page_ok, "Firefox homepage file (Snap-visible)", "expected a non-hidden local file inside the home directory")
if page_ok:
    try:
        is_ares = "<title>Ares · Start</title>" in local_page.read_text(encoding="utf-8")
    except OSError:
        is_ares = False
    check(is_ares, "Ares local homepage")
policy_bookmarks = policy.get("policies", {}).get("Bookmarks", [])
if isinstance(policy_bookmarks, list):
    toolbar = [b for b in policy_bookmarks if isinstance(b, dict) and b.get("Placement") == "toolbar"]
    check(len(toolbar) == 8 and all(b.get("Title") == "" for b in toolbar), "Firefox icon-only toolbar policy", "actual favicons may populate after visiting sites")
    menu = [b for b in policy_bookmarks if isinstance(b, dict) and b.get("Placement") == "menu" and b.get("Title")]
    check(bool(menu), "Firefox named bookmarks menu policy", f"{len(menu)} named entries")
else:
    report("FAIL", "Firefox bookmarks policy", "missing or invalid")

check(Path("/usr/share/wordlists/rockyou.txt").is_file() and Path("/usr/share/wordlists/rockyou.txt.gz").is_file(), "RockYou wordlist files")
check(any(p.is_dir() for p in (Path("/usr/share/wordlists/seclists"), Path("/usr/share/wordlists/SecLists"), Path("/usr/share/seclists"))), "SecLists directory")
for name in ("dirb", "dirbuster", "dnsmap.txt", "fasttrack.txt", "fern-wifi"):
    check((Path("/usr/share/wordlists") / name).exists(), "Wordlist " + name)
for pkg in ("asleap", "hostapd-wpe"):
    if installed(pkg):
        report("PASS", pkg, "optional source build installed")
    else:
        report("SKIP", pkg, "opt-in source build")
report("SKIP", "Optional Ghidra / MobSF and active lab runtime tests", "not automatically installed or started by doctor")

print("\nSummary: " + " | ".join(f"{k} {v}" for k, v in counts.items()))
print("FAIL = missing or broken; WARN = preference, optional component, or session discrepancy; SKIP = manual/not applicable.")
sys.exit(1 if counts["FAIL"] else 0)
PY
