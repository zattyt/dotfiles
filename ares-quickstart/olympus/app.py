"""Olympus — Ares desktop preferences and welcome screen."""

import runpy
import subprocess
import sys
from pathlib import Path
from functools import lru_cache

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gdk, GdkPixbuf, Gio, GLib, Gtk
import model as m

PAGES = {
    "Appearance": ("applications-graphics-symbolic", ["wallpaper", "dark", "accent", "border"]),
    "Desktop": (
        "video-display-symbolic",
        ["panel", "meters", "timestamps", "dock", "autohide", "icons"],
    ),
    "Windows": ("view-grid-symbolic", ["gap", "tile"]),
    "Terminal": ("utilities-terminal-symbolic", ["theme", "opacity", "logo"]),
    "Files": ("folder-symbolic", ["list", "folders", "bookmarks", "actions"]),
    "Startup": ("system-shutdown-symbolic", []),
    "Shortcuts": ("input-keyboard-symbolic", []),
    "Maintenance": ("preferences-system-symbolic", []),
}
NAMES = dict(
    wallpaper="Wallpaper",
    dark="Prefer dark applications",
    accent="Accent color",
    border="Dock and Ghostty borders",
    panel="Floating top bar",
    meters="CPU and RAM",
    timestamps="Banner timestamps",
    dock="Dock position",
    autohide="Auto-hide dock",
    icons="Dock icon size",
    gap="Window gap",
    tile="Start with automatic tiling",
    theme="Ghostty theme",
    opacity="Terminal opacity",
    logo="Fastfetch artwork",
    list="Compact list view",
    folders="Color-coded folders",
    bookmarks="Ares bookmarks",
    actions="Ares right-click actions",
)
KEYS = [
    ("Terminal", "Super + Enter"),
    ("Browser", "Super + B"),
    ("Notes", "Super + N"),
    ("Files", "Super + E"),
    ("Launcher", "Super + /"),
    ("Olympus", "Super + Alt + A"),
    ("Applications", "Super + A"),
    ("GNOME app grid", "Super + Shift + A"),
    ("Toggle tiling", "Super + T"),
    ("Float window", "Super + Shift + Space"),
    ("Fullscreen", "Super + F"),
    ("Close window", "Alt + Shift + Q / Alt + F4"),
    ("Focus neighbor", "Super + Alt + H/J/K/L"),
    ("Move window", "Super + Alt + Shift + H/J/K/L"),
    ("Workspace", "Super + Alt + 1–5"),
    ("Move to workspace", "Super + Alt + Shift + 1–5"),
    ("Search Olympus", "Ctrl + K"),
]
V, H = Gtk.Orientation.VERTICAL, Gtk.Orientation.HORIZONTAL
START, CENTER, END = Gtk.Align.START, Gtk.Align.CENTER, Gtk.Align.END
PALETTES = {
    "Carbonfox": ("#161616", "#82b6ff"),
    "Kanagawa Wave": ("#1f1f28", "#e6c384"),
    "Tokyo Night": ("#1a1b26", "#7aa2f7"),
    "Ayu Dark": ("#0a0e14", "#e6b450"),
}


art = runpy.run_path(str(m.ROOT / "startup/branding.py"))


def logo_texture(name):
    rows = art["portraits"][m.LOGOS[name]]
    palette = [bytes.fromhex(c) + bytes([255 if i else 0]) for i, c in enumerate(art["PALETTE"])]
    data = b"".join(palette[int(c, 16)] for row in rows for c in row)
    return Gdk.MemoryTexture.new(
        len(rows[0]), len(rows), Gdk.MemoryFormat.R8G8B8A8, GLib.Bytes.new(data), 4 * len(rows[0])
    )


def box(*children, vertical=False, space=9, css=None, **kw):
    b = Gtk.Box(orientation=V if vertical else H, spacing=space, **kw)
    if css:
        b.add_css_class(css)
    for w in children:
        b.append(w)
    return b


def text(value, css="", **kw):
    w = Gtk.Label(label=str(value), xalign=0, **kw)
    for c in css.split():
        w.add_css_class(c)
    return w


def button(child, fn, css="flat"):
    b = Gtk.Button(child=text(child, halign=CENTER) if isinstance(child, str) else child)
    for c in css.split():
        b.add_css_class(c)
    b.connect("clicked", lambda *_: fn())
    return b


def icon(name, size=18):
    return (
        Gtk.Image.new_from_icon_name(name)
        if size == 18
        else Gtk.Image(icon_name=name, pixel_size=size)
    )


def pad(w, n):
    w.set_margin_top(n)
    w.set_margin_bottom(n)
    w.set_margin_start(n)
    w.set_margin_end(n)
    return w


def scroll(child):
    sc = Gtk.ScrolledWindow(child=child, vexpand=True, hexpand=True)
    sc.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
    return sc


@lru_cache(maxsize=10)
def texture(path, width):
    pixbuf = GdkPixbuf.Pixbuf.new_from_file_at_scale(str(path), width, -1, True)
    return Gdk.Texture.new_for_pixbuf(pixbuf)


def picture(path, height):
    w = Gtk.Picture(can_shrink=True, content_fit=Gtk.ContentFit.COVER, height_request=height)
    if path.is_file():
        w.set_paintable(texture(path, 360 if height <= 100 else 1280))
    return w


class Olympus(Adw.Application):
    def __init__(self, welcome=False):
        super().__init__(application_id=m.APP_ID)
        self.welcome = welcome
        self.win = None

    def do_activate(self):
        if self.win:
            self.win.present()
            return
        Adw.StyleManager.get_default().set_color_scheme(Adw.ColorScheme.FORCE_DARK)
        self.win = Gtk.ApplicationWindow(
            application=self, title="Olympus", default_width=1110, default_height=730
        )
        self.win.add_css_class("olympus")
        self.win.connect("close-request", self.close_request)
        self.css = Gtk.CssProvider()
        Gtk.StyleContext.add_provider_for_display(self.win.get_display(), self.css, 800)
        try:
            self.saved = m.load() if m.PROFILE.exists() else m.DEFAULT.copy()
        except Exception as exc:
            self.alert("Profile unavailable", str(exc))
            self.saved = m.DEFAULT.copy()
        self.pending = self.saved.copy()
        self.preview = None
        self.restyle()
        header = Gtk.HeaderBar()
        mark = Gtk.Image.new_from_file(str(m.ROOT / "startup/medallion.png"))
        mark.set_pixel_size(30)
        header.pack_start(button(box(mark, text("Olympus", "serif")), lambda: self.go("Home")))
        self.search = Gtk.SearchEntry(
            placeholder_text="Search settings    Ctrl K", width_request=230
        )
        self.search.connect("search-changed", self.find)
        header.set_title_widget(self.search)
        header.pack_end(button(icon("preferences-system-symbolic"), lambda: self.go("Maintenance")))
        self.win.set_titlebar(header)
        for action, key, fn in [
            ("search", "<Control>k", self.search.grab_focus),
            ("save", "<Control>Return", self.commit),
        ]:
            a = Gio.SimpleAction.new(action, None)
            a.connect("activate", lambda *_, cb=fn: cb())
            self.add_action(a)
            self.set_accels_for_action("app." + action, [key])
        self.content = box(vexpand=True)
        self.status = text("", "muted", hexpand=True, wrap=True)
        self.apply = button("Apply changes", self.commit, "primary")
        self.discard = button("Discard", self.revert)
        bottom = box(self.status, self.discard, self.apply, css="bar")
        self.win.set_child(box(self.content, bottom, vertical=True, space=0))
        self.go("Home")
        self.win.present()
        if self.welcome:
            m.write(m.MARKER, "1\n")
            m.WELCOME.unlink(missing_ok=True)

    def restyle(self):
        p = self.pending
        bg, fg = PALETTES[p["theme"]]
        rgb = ",".join(str(x) for x in bytes.fromhex(bg[1:]))
        css = (m.HERE / "olympus.css").read_text().replace("@ares", m.COLORS[p["accent"]])
        css += f""".olympus .console {{background-color: rgba({rgb},{p["opacity"] / 100});
            color: {fg}; border: {p["border"]}px solid {m.COLORS[p["accent"]]};}}"""
        self.css.load_from_data(css.encode())

    def alert(self, title, detail):
        Gtk.AlertDialog(message=title, detail=detail).show(self.win)

    def close_request(self, *_):
        if self.pending == self.saved:
            return False
        self.confirm("Discard unapplied changes?", self.quit)
        return True

    def confirm(self, title, fn):
        dialog = Gtk.AlertDialog(
            message=title, buttons=["Cancel", "Continue"], cancel_button=0, default_button=0
        )

        def response(d, res):
            if d.choose_finish(res) == 1:
                fn()

        dialog.choose(self.win, None, response)

    def feedback(self):
        count = sum(self.saved[k] != v for k, v in self.pending.items())
        self.apply.set_sensitive(bool(count))
        self.discard.set_sensitive(bool(count))
        self.status.set_text(
            f"{count} unsaved change" + ("s" if count != 1 else "")
            if count
            else "Ares  /  " + self.pending["wallpaper"]
        )

    def update(self, key, value):
        self.pending[key] = value
        if key in ("theme", "accent", "border", "opacity"):
            self.restyle()
        self.feedback()
        if self.preview:
            self.draw()

    def revert(self):
        self.pending = self.saved.copy()
        self.restyle()
        self.go(self.page)

    def reset(self, keys):
        self.pending.update({k: m.DEFAULT[k] for k in keys})
        self.restyle()
        self.go(self.page)

    def commit(self):
        if self.saved == self.pending:
            return
        try:
            m.apply(self.saved, self.pending)
        except Exception as exc:
            self.alert("Could not apply profile", str(exc))
            return
        self.saved = self.pending.copy()
        self.go(self.page)
        self.status.set_text(
            "Saved. Sign out and back in for Shell and Files changes. Reopen Ghostty for terminal changes."
        )

    def find(self, *_):
        term = self.search.get_text().strip().casefold()
        if term:
            self.go("Search", term)
        elif self.page == "Search":
            self.go("Home")

    def go(self, page, term=""):
        self.page = page
        self.preview = None
        self.dock_preview = None
        if not term and self.search.get_text():
            self.search.set_text("")
        while self.content.get_first_child():
            self.content.remove(self.content.get_first_child())
        self.feedback()
        if page == "Home":
            self.content.append(scroll(self.home()))
            return
        side = box(vertical=True, css="side", space=4)
        for name in ["Home", *PAGES]:
            im = "go-home-symbolic" if name == "Home" else PAGES[name][0]
            side.append(
                button(
                    box(icon(im), text(name, hexpand=True)),
                    lambda n=name: self.go(n),
                    "active" if name == page else "flat",
                )
            )
        self.content.append(side)
        self.body = pad(box(vertical=True, space=14), 18)
        self.content.append(scroll(self.body))
        head = box(text(page, "serif", hexpand=True))
        self.body.append(head)
        if page == "Search":
            self.results(term)
        elif page == "Shortcuts":
            self.body.append(self.key_list(KEYS))
        elif page == "Maintenance":
            self.maintenance()
        elif page == "Startup":
            self.startup()
        else:
            keys = PAGES[page][1]
            head.append(button("Reset section", lambda: self.reset(keys)))
            if page in ("Appearance", "Desktop", "Windows", "Terminal"):
                self.preview = Gtk.Overlay()
                self.preview.set_overflow(Gtk.Overflow.HIDDEN)
                self.preview.add_css_class("scene")
                self.body.append(self.preview)
                self.body.append(text("Preview   /   Sample desktop and resource values", "muted"))
                self.draw()
            if page == "Appearance":
                thumbs = box(homogeneous=True)
                for name, path in list(m.WALLS.items())[:3]:
                    b = button(
                        box(picture(path, 60), text(name, halign=CENTER), vertical=True, space=4),
                        lambda k=name: self.choose_wall(k),
                        "thumb",
                    )
                    b.set_sensitive(path.is_file())
                    if self.pending["wallpaper"] == name:
                        b.add_css_class("chosen")
                    thumbs.append(b)
                self.body.append(thumbs)
            group = box(vertical=True, css="card", space=10)
            for key in keys:
                group.append(self.control(key))
            self.body.append(group)
            if page == "Files":
                self.body.append(
                    text(
                        "Uses your Papirus folder palette and the Ares bookmark and action sets.",
                        "muted",
                        wrap=True,
                    )
                )

    def results(self, term):
        count = 0
        for page, (_, keys) in PAGES.items():
            for label in [page] + [NAMES[k] for k in keys]:
                if term in label.casefold():
                    self.body.append(
                        button(
                            box(text(label, hexpand=True), text(page, "muted")),
                            lambda p=page: self.go(p),
                            "card",
                        )
                    )
                    count += 1
        tools = {
            "Profile import and export": "Maintenance",
            "Backups and restore": "Maintenance",
            "Refresh wallpapers": "Maintenance",
            "Account picture and login screen": "Startup",
            "Boot splash": "Startup",
        }
        for title, target in tools.items():
            if term in title.casefold():
                self.body.append(button(title, lambda n=target: self.go(n), "card"))
                count += 1
        for label, binding in KEYS:
            if term in (label + " " + binding).casefold():
                self.body.append(
                    button(
                        box(text(label, hexpand=True), text(binding, "key")),
                        lambda: self.go("Shortcuts"),
                    )
                )
                count += 1
        if not count:
            self.body.append(text("No settings or shortcuts match.", "muted"))

    def control(self, k):
        row = box(text(NAMES[k], hexpand=True))
        v = self.pending[k]
        if k in m.CHOICES:
            opts = m.CHOICES[k]
            w = Gtk.DropDown.new_from_strings(opts)
            w.set_selected(opts.index(v))

            def choose(*_):
                value = opts[w.get_selected()]
                if k == "wallpaper":
                    self.choose_wall(value)
                else:
                    self.update(k, value)

            w.connect("notify::selected", choose)
        elif k in m.LIMITS:
            lo, hi = m.LIMITS[k]
            w = Gtk.Scale.new_with_range(H, lo, hi, 1)
            w.set_size_request(150, -1)
            w.set_value(v)
            value = text("", "mono", width_chars=6)

            def change(*_):
                n = round(w.get_value())
                value.set_text(str(n) + ("%" if k == "opacity" else " px"))
                if self.pending[k] != n:
                    self.update(k, n)

            change()
            w.connect("value-changed", change)
            row.append(value)
        else:
            w = Gtk.Switch(active=v, valign=CENTER)
            w.connect("notify::active", lambda *_: self.update(k, w.get_active()))
        row.append(w)
        return row

    def choose_wall(self, value):
        self.update("wallpaper", value)
        self.go("Appearance")

    def draw(self):
        p = self.pending
        old = self.preview.get_child()
        if not old:
            self.image = picture(m.WALLS[p["wallpaper"]], 220)
            self.preview.set_child(self.image)
        else:
            self.preview.remove_overlay(self.layer)
            path = m.WALLS[p["wallpaper"]]
            self.image.set_paintable(texture(path, 1280) if path.is_file() else None)
        gap = 8 + p["gap"]
        layer = box(vertical=True, space=5)
        self.layer = layer
        self.preview.add_overlay(layer)
        top = box(
            text(" Ares   01  02  03  04  05 ", "chip"),
            box(hexpand=True),
            text(" Fri   9:41 ", "chip"),
            box(hexpand=True),
            text(
                " CPU 12%   RAM 4.2G " if p["meters"] and p["panel"] else " Sound   Wi-Fi ", "chip"
            ),
        )
        if not p["panel"]:
            top.add_css_class("chip")
        layer.append(pad(top, 7))
        size = round(p["icons"] * 0.45)
        dock = box(
            *[
                icon(k, size)
                for k in ["utilities-terminal-symbolic", "web-browser-symbolic", "folder-symbolic"]
            ],
            vertical=p["dock"] != "Bottom",
            css="chip",
            space=5,
        )
        dock.set_halign({"Left": START, "Right": END, "Bottom": CENTER}[p["dock"]])
        dock.set_valign(END if p["dock"] == "Bottom" else CENTER)
        dock.set_opacity(0.65 if p["autohide"] else 1.0)
        if self.dock_preview is not None:
            self.preview.remove_overlay(self.dock_preview)
        self.dock_preview = pad(dock, 8)
        self.preview.add_overlay(dock)
        if p["dock"] == "Left":
            gap += size + 28
        mark = (
            icon("image-x-generic-symbolic", 34)
            if p["logo"] == "Scene"
            else Gtk.Picture(paintable=logo_texture(p["logo"]), width_request=58, height_request=58)
        )
        mini = box(
            mark,
            box(
                text("zain@ares    ~"),
                text(p["theme"] + "    " + str(p["opacity"]) + "%"),
                text(p["logo"] + "   /   " + str(p["gap"]) + " px"),
                vertical=True,
            ),
            css="console",
            halign=START,
            valign=END,
            vexpand=True,
        )
        mini.set_margin_start(gap)
        mini.set_margin_bottom(8 + p["gap"] + (size + 14 if p["dock"] == "Bottom" else 0))
        layer.append(mini)

    def key_list(self, items):
        panel = box(vertical=True, css="card")
        panel.append(text("Quick keys", "serif"))
        for title, accel in items:
            panel.append(box(text(title, hexpand=True), text(accel, "key")))
        if len(items) < len(KEYS):
            panel.append(button("All shortcuts", lambda: self.go("Shortcuts"), "flat accent"))
        return panel

    def home(self):
        p = self.pending
        hero = Gtk.Overlay()
        hero.set_overflow(Gtk.Overflow.HIDDEN)
        hero.add_css_class("scene")
        hero.set_child(picture(m.WALLS[p["wallpaper"]], 180))
        hero_button = button("Customize desktop", lambda: self.go("Appearance"), "primary")
        hero_button.set_halign(START)
        hero.add_overlay(
            box(
                text("Welcome to Ares", "headline"),
                text((GLib.get_os_info("PRETTY_NAME") or "Ubuntu") + "  /  GNOME", "mono"),
                hero_button,
                vertical=True,
                css="hero",
                valign=Gtk.Align.FILL,
            )
        )
        grid = Gtk.Grid(row_spacing=10, column_spacing=10, column_homogeneous=True, hexpand=True)
        details = [
            p["wallpaper"] + " · " + p["accent"],
            p["dock"] + " dock",
            str(p["gap"]) + " px gap",
            "Ghostty · " + str(p["opacity"]) + "%",
            "List view" if p["list"] else "Icon view",
            "Boot and sign-in",
        ]
        for i, name in enumerate(list(PAGES)[:6]):
            im = icon(PAGES[name][0], 22)
            im.add_css_class("tile-icon")
            tile = box(
                im,
                box(text(name, "heading"), text(details[i], "muted"), vertical=True, space=4),
                valign=CENTER,
            )
            grid.attach(button(tile, lambda n=name: self.go(n), "card"), i % 2, i // 2, 1, 1)
        foot = box(
            text("Super + Alt + A    Open Olympus", "muted", hexpand=True),
            button("Maintenance", lambda: self.go("Maintenance")),
        )
        return pad(
            box(hero, box(grid, self.key_list(KEYS[:5]), space=14), foot, vertical=True, space=16),
            20,
        )

    def startup(self):
        self.body.append(
            box(
                picture(m.ROOT / "startup/medallion.png", 100),
                box(
                    text("Ares startup artwork", "serif"),
                    text(
                        "Fractured Portrait splash and login background\nMedallion account picture",
                        "muted",
                    ),
                    vertical=True,
                ),
                css="card",
            )
        )
        self.body.append(
            text(
                "Apply or restore the three startup assets together. Ghostty will ask for sudo and rebuild boot images. Reboot after it succeeds.",
                wrap=True,
            )
        )
        for label, mode in [("Apply Ares artwork", "apply"), ("Restore original artwork", "undo")]:
            self.body.append(
                button(
                    label,
                    lambda x=mode: self.confirm(
                        "Run startup setup in Ghostty?", lambda: self.run_startup(x)
                    ),
                    "card",
                )
            )

    def run_startup(self, mode):
        try:
            m.backup(self.saved)
            subprocess.Popen(
                [
                    "ghostty",
                    "--wait-after-command",
                    "-e",
                    "bash",
                    str(m.ROOT / "startup/setup.sh"),
                    mode,
                ]
            )
        except OSError as exc:
            self.alert("Startup unavailable", str(exc))

    def maintenance(self):
        for label, fn in [
            ("Export pending profile", lambda: self.transfer(True)),
            ("Import profile for review", lambda: self.transfer(False)),
            ("Refresh wallpapers from personal-design", self.refresh),
            ("Reset all preferences for review", lambda: self.reset(m.DEFAULT)),
        ]:
            self.body.append(button(label, fn, "card"))
        self.body.append(text("Previous profiles", "serif"))
        self.body.append(
            text("Choose a backup to review it. Apply changes to restore it.", "muted")
        )
        backups = sorted(m.BACKUPS.glob("*.json"), reverse=True)
        if not backups:
            self.body.append(text("No backups yet.", "muted"))
        for path in backups:
            self.body.append(button(path.stem, lambda f=path: self.review(f), "card"))

    def refresh(self):
        try:
            m.refresh_wallpapers()
            texture.cache_clear()
            self.alert("Wallpapers refreshed", "Reopen Appearance to see the updated previews.")
        except Exception as exc:
            self.alert("Refresh failed", str(exc))

    def review(self, path):
        try:
            p = m.load(path)
        except Exception as exc:
            self.alert("Profile rejected", str(exc))
            return
        self.pending = p
        self.restyle()
        self.go("Appearance")

    def transfer(self, save):
        picker = Gtk.FileDialog(title="Export profile" if save else "Import profile")

        def done(dialog, result):
            try:
                file = dialog.save_finish(result) if save else dialog.open_finish(result)
                if not file.get_path():
                    raise ValueError("Choose a local file")
                path = Path(file.get_path())
                if save:
                    if path.resolve() == m.PROFILE.resolve() or path.suffix.lower() != ".json":
                        raise ValueError("Choose a separate .json file")
                    m.write(path, m.dump(m.validate(self.pending)))
                    self.status.set_text("Exported " + path.name)
                else:
                    self.review(path)
            except GLib.Error as exc:
                if not exc.matches(Gtk.dialog_error_quark(), Gtk.DialogError.DISMISSED):
                    self.alert("File unavailable", str(exc))
            except Exception as exc:
                self.alert("File unavailable", str(exc))

        if save:
            picker.set_initial_name("Olympus.json")
            picker.save(self.win, None, done)
        else:
            picker.open(self.win, None, done)


if __name__ == "__main__":
    welcome = "--welcome" in sys.argv
    if welcome and m.MARKER.exists():
        m.WELCOME.unlink(missing_ok=True)
        sys.exit(0)
    sys.exit(Olympus(welcome).run([sys.argv[0]]))
