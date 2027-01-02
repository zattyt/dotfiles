"""Ares local file actions for Nautilus 50."""
import hashlib
import os
from pathlib import Path
import shutil
import subprocess
import threading
from urllib.parse import quote

import gi
gi.require_version('Nautilus', '4.1')
from gi.repository import Gio, GLib, GObject, Nautilus


def window():
    return Gio.Application.get_default().get_active_window()


def alert(message):
    from gi.repository import Gtk
    Gtk.AlertDialog(message=message).show(window())


def copy(text):
    window().get_clipboard().set(GObject.Value(str, text))


def terminal(directory, edit=None):
    cmd = ['ghostty', '--working-directory=' + str(directory)]
    if edit:
        local = Path.home() / '.local/bin/nvim'
        nvim = str(local) if os.access(local, os.X_OK) else 'nvim'
        cmd.extend(['-e', nvim, '--', str(edit)])
    subprocess.Popen(cmd)


def new_note(folder):
    for i in range(1, 10001):
        note = folder / ('Untitled.md' if i == 1 else f'Untitled {i}.md')
        try:
            note.touch(exist_ok=False)
        except FileExistsError:
            continue
        terminal(folder, note)
        return
    raise OSError('No free note name')


def obsidian(path):
    uri = 'obsidian://open?path=' + quote(str(path), safe='')
    if shutil.which('obsidian'):
        subprocess.Popen(['obsidian', uri])
    else:
        subprocess.Popen(['flatpak', 'run', 'md.obsidian.Obsidian', uri])


def checksum(path):
    def done(value):
        copy(value)
        alert('SHA-256 copied to clipboard\n' + value)
        return GLib.SOURCE_REMOVE

    def worker():
        try:
            if not path.is_file():
                raise OSError('Choose a regular file')
            with path.open('rb') as stream:
                digest = hashlib.file_digest(stream, 'sha256').hexdigest()
            GLib.idle_add(done, digest)
        except OSError as error:
            GLib.idle_add(alert, str(error))

    threading.Thread(target=worker, daemon=True).start()


def compress():
    if not window().activate_action('view.compress', None):
        alert('Compression is unavailable for this selection.')


def action(key, label, fn=None, *args):
    item = Nautilus.MenuItem.new('Ares::' + key, label, label, None)
    if fn:
        def run(_item):
            try:
                fn(*args)
            except (OSError, GLib.Error) as error:
                alert(str(error))
        item.connect('activate', run)
    return item


def actions(files, background=False):
    if not files:
        return []
    locations = [item.get_location() for item in files]
    if any(not f or not f.is_native() or not f.get_path() for f in locations):
        return []
    paths = [Path(f.get_path()) for f in locations]
    single = len(paths) == 1
    directory = single and files[0].is_directory()
    path = paths[0]
    direct, extra = [], []
    if directory:
        direct.append(action('Terminal', 'Open in Ghostty', terminal, path))
    if single:
        direct.append(action('Editor', 'Open in Neovim', terminal,
                             path if directory else path.parent, path))
    direct.append(action('Path', 'Copy Absolute Path' if single else 'Copy Absolute Paths',
                         copy, '\n'.join(map(str, paths))))
    extra.append(action('Name', 'Copy Filename' if single else 'Copy Filenames',
                        copy, '\n'.join(p.name for p in paths)))
    if directory:
        extra.append(action('Note', 'Create Markdown Note', new_note, path))
    elif single:
        if path.suffix.lower() in ('.md', '.markdown'):
            extra.append(action('OpenNote', 'Open in Obsidian', obsidian, path))
        extra.append(action('Hash', 'Calculate SHA-256', checksum, path))
    if not background:
        extra.append(action('Archive', 'Compress to Archive…', compress))
    sub = Nautilus.Menu.new()
    for item in extra:
        sub.append_item(item)
    parent = action('Tools', 'Ares')
    parent.set_submenu(sub)
    return direct + [parent]


class AresMenu(GObject.GObject, Nautilus.MenuProvider):
    def get_file_items(self, files):
        return actions(files)

    def get_background_items(self, current_folder):
        return actions([current_folder], background=True)
