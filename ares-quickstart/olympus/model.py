"""Olympus profiles. Only validated, predefined choices may reach desktop settings."""

import datetime
import json
from pathlib import Path
import runpy
import tempfile

from gi.repository import Gio, GLib

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
DATA = Path(GLib.get_user_data_dir())
CONFIG = Path(GLib.get_user_config_dir())
STATE = CONFIG / "ares"
PROFILE = STATE / "profile.json"
BACKUPS = STATE / "backups"
EXT = DATA / "gnome-shell/extensions/last-train@zattyt.local"
WALL = DATA / "backgrounds/personal-design"
GHOST = CONFIG / "ghostty"
DEFAULT = json.loads((HERE / "defaults.json").read_text())
WALLS = {
    key: WALL / (key.replace(" ", "-") + ".png")
    for key in (
        "Last Train",
        "Winter Bell",
        "Ferry Lights",
        "Winter Bell Wide",
        "Ferry Lights Wide",
    )
}
COLORS = {
    "Coral": "#ff9182",
    "Blue": "#82b6ff",
    "Gold": "#e6c384",
    "Mint": "#7adbbe",
    "Lilac": "#be95ff",
}
SYSTEM = dict(zip(COLORS, ("orange", "blue", "yellow", "teal", "purple")))
LOGOS = {
    "Fractured Portrait": "fracture",
    "Marble": "marble",
    "Compact": "compact",
    "Etch": "etch",
    "Scene": "scene",
}
CHOICES = {
    "wallpaper": list(WALLS),
    "accent": list(COLORS),
    "logo": list(LOGOS),
    "dock": ["Left", "Right", "Bottom"],
    "theme": ["Carbonfox", "Kanagawa Wave", "Tokyo Night", "Ayu Dark"],
}
LIMITS = {"gap": (0, 48), "border": (0, 4), "icons": (16, 64), "opacity": (40, 100)}
FILES = {"folders", "bookmarks", "actions"}


def validate(p):
    if type(p) is not dict or set(p) != set(DEFAULT) or p["version"] != 1:
        raise ValueError("Expected a complete Olympus v1 profile")
    for key, value in p.items():
        if type(value) is not type(DEFAULT[key]):
            raise ValueError("Wrong type for " + key)
        if key in CHOICES and value not in CHOICES[key]:
            raise ValueError("Unknown choice for " + key)
        if key in LIMITS and not LIMITS[key][0] <= value <= LIMITS[key][1]:
            raise ValueError("Out of range: " + key)
    return p


def load(path=None):
    if path is None:
        path = PROFILE
    if path.stat().st_size > 16384:
        raise ValueError("This is too large to be an Olympus profile")
    return validate(json.loads(path.read_text()))


def write(path, content):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=path.parent) as d:
        temp = Path(d) / "new"
        temp.write_bytes(content if isinstance(content, bytes) else content.encode())
        temp.replace(path)


def dump(obj):
    return json.dumps(obj, indent=2) + "\n"


def backup(p):
    stamp = datetime.datetime.now().strftime("%Y-%m-%d %H-%M-%S.%f")
    path = BACKUPS / (stamp + ".json")
    write(path, dump(validate(p)))
    return path


def settings(name):
    source = Gio.SettingsSchemaSource.get_default()
    if not source.lookup(name, True):
        folder = Path("/usr/share/gnome-shell/extensions/ubuntu-dock@ubuntu.com/schemas")
        if folder.is_dir():
            source = Gio.SettingsSchemaSource.new_from_directory(str(folder), source, False)
    schema = source.lookup(name, True)
    if not schema:
        raise ValueError("Missing settings schema: " + name)
    return Gio.Settings.new_full(schema, None, None)


def changes(p, keys):
    # Build the full write plan first. Do not touch a Git-managed config.
    output, prefs = {}, []
    color, width = COLORS[p["accent"]], p["border"]

    def pref(name, key, val):
        s = settings("org.gnome." + name)
        spec = s.props.settings_schema
        if not spec.has_key(key) or not s.is_writable(key):
            raise ValueError("Unavailable preference: " + key)
        k = spec.get_key(key)
        v = GLib.Variant(k.get_value_type().dup_string(), val)
        if not k.range_check(v):
            raise ValueError("Unsupported preference: " + key)
        prefs.append((s, key, v, s.get_user_value(key)))

    if "wallpaper" in keys:
        path = WALLS[p["wallpaper"]]
        if not path.is_file():
            raise ValueError("Refresh the wallpaper collection first: " + path.name)
        for key in ("picture-uri", "picture-uri-dark"):
            pref("desktop.background", key, path.as_uri())
        pref("desktop.screensaver", "picture-uri", path.as_uri())
    if "dark" in keys:
        pref("desktop.interface", "color-scheme", "prefer-dark" if p["dark"] else "default")
        pref("desktop.interface", "gtk-theme", "Yaru-dark" if p["dark"] else "Yaru")
    if "accent" in keys:
        pref("desktop.interface", "accent-color", SYSTEM[p["accent"]])
    if "list" in keys:
        pref(
            "nautilus.preferences",
            "default-folder-viewer",
            "list-view" if p["list"] else "icon-view",
        )
    dock = "shell.extensions.dash-to-dock"
    if "icons" in keys:
        pref(dock, "dash-max-icon-size", p["icons"])
    if "dock" in keys:
        pref(dock, "dock-position", p["dock"].upper())
    if "autohide" in keys:
        pref(dock, "dock-fixed", not p["autohide"])
        pref(dock, "autohide", p["autohide"])
        if p["autohide"]:
            dock_spec = settings("org.gnome." + dock).props.settings_schema
            for key in ("require-pressure-to-show", "manualhide"):
                if dock_spec.has_key(key):
                    pref(dock, key, False)
    if keys & {"panel", "meters", "timestamps", "tile", "gap", "accent", "border"}:
        identity = json.loads((EXT / "identity.json").read_text())
        identity.update(
            accent=color,
            gap=p["gap"],
            hybrid=p["panel"],
            auto=p["tile"],
            meters=p["meters"],
            timestamps=p["timestamps"],
        )
        output[EXT / "identity.json"] = dump(identity)
        css = (
            (EXT / "menu.css")
            .read_text()
            .replace("@ACCENT@", color)
            .replace("@BG@", identity["bg"])
        )
        if p["panel"]:
            css += (ROOT / "shell/hybrid.css").read_text().replace("#ff9182", color)
        css += (
            "\n#dashtodockContainer .dash-background { border-radius: 16px; "
            f"box-shadow: 0 0 0 {width}px {color}; }}\n"
            f".last-train-launcher {{ background-color: {identity['bg']}; border-radius: 16px; border: 1px solid {color}; }}\n"
        )
        output[EXT / "stylesheet.css"] = css
    if keys & {"opacity", "theme", "border", "accent"}:
        base = GHOST / "last-train-base.ghostty"
        wrapper = GHOST / "last-train.ghostty"
        live = GHOST / "config.ghostty"
        if (
            GHOST.is_symlink()
            or not base.is_file()
            or not live.is_symlink()
            or live.resolve() != wrapper.resolve()
        ):
            if keys & {"opacity", "theme", "border"}:
                raise ValueError("Apply the Last Train desktop preset to enable Ghostty overrides.")
        else:
            css = GHOST / "last-train.css"
            output[css] = (
                "window.csd:not(.maximized):not(.fullscreen):not(.tiled) { border-radius: 12px; "
                f"box-shadow: 0 0 0 {width}px {color}, 0 8px 22px rgba(0,0,0,0.32); }}\n"
            )
            output[wrapper] = (
                f"config-file = {base.resolve()}\ngtk-custom-css = {css}\n"
                f"theme = {p['theme']}\nbackground-opacity = {p['opacity'] / 100:.2f}\n"
            )
    if keys & {"logo", "accent"}:
        root = CONFIG / "fastfetch"
        if root.is_symlink():
            raise ValueError("Fastfetch directory is a link")
        config = root / "config.jsonc"
        ff = json.loads(config.read_text())
        if "logo" in keys:
            art = runpy.run_path(str(ROOT / "startup/branding.py"))
            name = LOGOS[p["logo"]]
            file = root / ("urban.txt" if name == "scene" else "ares.txt")
            output[file] = (
                art["art"]["last-train"].strip("\n")
                if name == "scene"
                else "\n".join(art["portrait"](name))
            ) + "\n"
            ff["logo"].update(source=str(file), type="file" if name == "scene" else "file-raw")
        rgb = "38;2;" + ";".join(map(str, bytes.fromhex(color[1:])))
        ff["display"]["color"]["keys"] = rgb
        ff["logo"]["color"]["1"] = rgb
        output[config] = dump(ff)
    return output, prefs


def files(p):
    wb = runpy.run_path(str(ROOT / "files/workbench.py"))
    wb["undo"]()
    wb["apply"](icons=p["folders"], links=p["bookmarks"], menu=p["actions"])


def apply(before, after):
    validate(before)
    validate(after)
    if PROFILE.exists() and load() != before:
        raise ValueError("Profile changed on disk. Reopen Olympus before applying.")
    keys = {k for k in after if before[k] != after[k]}
    if not keys:
        return
    output, prefs = changes(after, keys)
    output[PROFILE] = dump(after)
    if any(path.is_symlink() for path in output):
        raise ValueError("Refusing to replace a linked settings file")
    previous = {path: path.read_bytes() if path.exists() else None for path in output}
    backup(before)
    changed_files = False
    try:
        for path, content in output.items():
            write(path, content)
        for s, key, value, _ in prefs:
            if not s.set_value(key, value):
                raise RuntimeError("Could not set " + key)
        Gio.Settings.sync()
        if keys & FILES:
            changed_files = True
            files(after)
    except Exception:
        for path, content in previous.items():
            if content is None:
                path.unlink(missing_ok=True)
            else:
                write(path, content)
        for s, key, _, old in prefs:
            s.reset(key) if old is None else s.set_value(key, old)
        Gio.Settings.sync()
        if changed_files:
            files(before)
        raise


APP_ID = "io.github.zattyt.Olympus"
LAUNCHER = DATA / "applications" / (APP_ID + ".desktop")
WELCOME = CONFIG / "autostart" / LAUNCHER.name
MARKER = STATE / "welcomed"


def install(identity, scene, logo, gap):
    # The checkout is permanent, the same requirement as the linked dotfiles.
    entry = str(HERE / "app.py")
    if any(c in entry for c in "\n\r"):
        raise ValueError("Unsupported checkout path")
    for c in ("\\", '"', "$", chr(96)):
        entry = entry.replace(c, "\\" + c)
    entry = entry.replace("\\", "\\\\").replace("%", "%%")
    icon = DATA / "icons/hicolor/64x64/apps" / (APP_ID + ".png")
    write(icon, (ROOT / "startup/medallion.png").read_bytes())
    desktop = (
        "[Desktop Entry]\nType=Application\nName=Olympus\nComment=Ares desktop settings\n"
        f"Icon={icon}\nCategories=Settings;DesktopSettings;\nTerminal=false\n"
        f'Exec=/usr/bin/python3 -B "{entry}"'
    )
    write(LAUNCHER, desktop + "\n")
    if not MARKER.exists():
        write(WELCOME, desktop + " --welcome\n")
    selected = dict(
        DEFAULT,
        wallpaper=next(k for k, v in WALLS.items() if v.name == scene),
        logo=next(k for k, v in LOGOS.items() if v == logo),
        gap=gap,
        panel=identity == "last-train",
        accent={"last-train": "Coral", "kanagawa": "Gold", "carbonfox": "Blue"}[identity],
    )
    if PROFILE.exists():
        previous = load()
        if previous != selected:
            backup(previous)
    write(PROFILE, dump(validate(selected)))


def remove_launchers():
    for path in (LAUNCHER, WELCOME):
        path.unlink(missing_ok=True)


def refresh_wallpapers():
    from gi.repository import GdkPixbuf

    repo = ROOT.parent / "personal-design"
    if not repo.is_dir():
        repo = Path.home() / "personal-design"
    sources = {
        f: repo / ("examples" if k == "Last Train" else "wallpapers") / f.name
        for k, f in WALLS.items()
    }
    for src in sources.values():
        if not src.is_file() or not GdkPixbuf.Pixbuf.get_file_info(str(src))[0]:
            raise ValueError("Missing or unreadable image: " + str(src))
    backup(load())
    for dest, src in sources.items():
        write(dest, src.read_bytes())
