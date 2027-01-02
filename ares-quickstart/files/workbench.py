"""Install and selectively undo Ares Files additions for the desktop user."""
import hashlib
import json
import os
from pathlib import Path
import tempfile
import subprocess

from gi.repository import Gio, GLib

home = Path.home()
bookmarks = Path(GLib.get_user_config_dir()) / 'gtk-3.0/bookmarks'
extension = Path(GLib.get_user_data_dir()) / 'nautilus-python/extensions/ares.py'
state = Path(GLib.get_user_state_dir()) / 'last-train/files.json'
key = 'metadata::custom-icon-name'


def replace(path, payload):
    path.parent.mkdir(exist_ok=True, parents=True)
    with tempfile.TemporaryDirectory(dir=path.parent) as temp:
        new = Path(temp) / 'new'
        new.write_bytes(payload)
        new.replace(path)


def folders():
    def special(kind, fallback):
        location = GLib.get_user_special_dir(kind)
        return Path(location) if location else home / fallback

    dirs = GLib.UserDirectory
    pictures = special(dirs.DIRECTORY_PICTURES, 'Pictures')
    dots = Path(os.getenv('DOTFILES_DIR') or Path(__file__).resolve().parents[2]).expanduser().resolve()
    return [
        (special(dirs.DIRECTORY_DOCUMENTS, 'Documents'), 'blue-documents'),
        (special(dirs.DIRECTORY_DOWNLOAD, 'Downloads'), 'green-download'),
        (home / 'Projects', 'orange-code'),
        (dots, 'red-github'),
        (home / 'Documents/localVault', 'violet-notes'),
        (pictures / 'Screenshots', 'teal-pictures'),
    ]


def apply(icons=True, links=True, menu=True):
    saved = json.loads(state.read_text()) if state.exists() else {'lines': [], 'icons': {}}
    payload = Path(__file__).with_name('ares.py').read_bytes()
    digest = hashlib.sha256(payload).hexdigest()
    if extension.exists() and hashlib.sha256(extension.read_bytes()).hexdigest() not in (saved.get('digest'), digest):
        raise RuntimeError('Existing unrelated Nautilus extension at ' + str(extension))
    saved["digest"] = digest
    saved["menu"] = menu
    original = bookmarks.read_text() if bookmarks.exists() else ''
    locations = {row.partition(' ')[0].rstrip('/') for row in original.splitlines()}
    additions = []
    for folder, color in folders():
        if folder == home:
            continue
        if color in ('orange-code', 'teal-pictures', 'blue-documents', 'green-download'):
            folder.mkdir(parents=True, exist_ok=True)
        if not folder.is_dir():
            continue
        uri = folder.as_uri()
        if links and uri.rstrip('/') not in locations:
            locations.add(uri.rstrip('/'))
            additions.append(uri)
            if uri not in saved['lines']:
                saved['lines'].append(uri)
        if not icons: continue
        file = Gio.File.new_for_path(str(folder))
        try:
            info = file.query_info('metadata::custom-icon,metadata::custom-icon-name', Gio.FileQueryInfoFlags.NONE, None)
            if info.has_attribute('metadata::custom-icon') or info.has_attribute(key):
                continue
            icon = 'folder-' + color
            if file.set_attribute_string(key, icon, Gio.FileQueryInfoFlags.NONE, None):
                saved['icons'][str(folder)] = icon
        except GLib.Error as error:
            print('Folder icon unavailable:', folder, error.message)
    replace(state, json.dumps(saved, indent=2).encode())
    if additions:
        prefix = original + ('\n' if original and not original.endswith('\n') else '')
        replace(bookmarks.resolve(), (prefix + '\n'.join(additions) + '\n').encode())
    if menu: replace(extension, payload)
    print('Ares Files installed. Sign out and back in to load the menu.')


def undo():
    if not state.exists():
        return
    saved = json.loads(state.read_text())
    if bookmarks.exists():
        lines = bookmarks.read_text().splitlines(keepends=True)
        kept = [line for line in lines if line.rstrip('\r\n') not in saved['lines']]
        if kept != lines:
            replace(bookmarks.resolve(), ''.join(kept).encode())
    if saved.get("menu", True) and extension.is_file() and hashlib.sha256(extension.read_bytes()).hexdigest() == saved['digest']:
        extension.unlink()
    for path, icon in saved['icons'].items():
        if not Path(path).is_dir():
            continue
        file = Gio.File.new_for_path(path)
        info = file.query_info(key, Gio.FileQueryInfoFlags.NONE, None)
        if info.get_attribute_string(key) == icon:
            subprocess.run(['gio', 'set', '-d', path, key], check=True)
    state.unlink()
