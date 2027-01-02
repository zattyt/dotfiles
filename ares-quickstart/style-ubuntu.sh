#!/usr/bin/env bash
# Last Train | Ubuntu GNOME, workstation apps and local vault. Run from a terminal inside the VM.
set -eu
exec /usr/bin/python3 - "$@" <<'PY'
import argparse, json, os, shutil, subprocess, sys
from pathlib import Path
from gi.repository import Gio, GLib

parser = argparse.ArgumentParser(prog='style-ubuntu.sh', description='Apply your Last Train desktop style to this GNOME user. Installs workstation apps and configures your local Obsidian vault.')
mode = parser.add_mutually_exclusive_group()
mode.add_argument('--preview', action='store_true', help='Show settings without changing anything')
mode.add_argument('--undo', action='store_true', help='Restore GNOME preferences only. Apps, files, login shell and dotfile links remain.')
parser.add_argument('--wallpaper', type=Path, help='Use a local PNG or JPEG. Keep it in its current location.')
parser.add_argument('--scene',choices=['last-train','winter-bell','ferry-lights','winter-bell-wide','ferry-lights-wide'],help='Repository artwork (default: last-train)')
parser.add_argument('--refresh',action='store_true',help='Refresh all five GNOME wallpapers from the checkout or GitHub')
parser.add_argument('--identity',choices=['last-train','carbonfox','kanagawa'],default='last-train',help='Desktop and ASCII art preset')
parser.add_argument('--gap',type=int,default=10,help='Space in logical pixels around tiles, 0 to 48')
parser.add_argument('--desktop-only',action='store_true',help='Skip workstation, shell and vault provisioning when switching presets')
parser.add_argument('--shortcuts',action='store_true',help='Print the desktop shortcut list and exit')
for device in ('mouse','touchpad'):
    parser.add_argument('--'+device+'-scroll',choices=['natural','traditional','keep'],default='natural',
                        help='Scrolling direction (default: natural)')
args = parser.parse_args()
if args.shortcuts:
    print('''GNOME 50   |   Ares Desktop
Super + /                  Launcher (arrows, Enter, Escape)
                           Apps, recent files, workspace names, basic arithmetic
Super + Enter / B / N      Terminal / browser / notes on desktops 1 / 2 / 3
Super + E                  Files
Super + T                  Automatic tiling on/off (starts off)
Super + Shift + Space      Float and center window / return to tiling
Super + F                  Fullscreen
Super + Alt + H/J/K/L      Focus left / down / up / right
Add Shift                  Swap with neighbor or snap to that edge
Super + Alt + 1..5         Terminal / Browser / Notes / Workspace / Scratch
Add Shift                  Move current window and follow it
Disable only the extension: gnome-extensions disable last-train@zattyt.local''')
    sys.exit(0)
if not 0 <= args.gap <= 48:parser.error('Gap must be 0 to 48.')
if args.wallpaper and (args.scene or args.refresh): parser.error('Choose a local file or repository artwork.')
if args.undo and (args.scene or args.refresh): parser.error('Undo cannot select artwork.')
if args.undo and args.wallpaper:
    parser.error('Use --wallpaper only with apply or preview.')
if os.geteuid() == 0:
    sys.exit('Run as your desktop user without sudo.')
if not args.preview and not os.getenv('DBUS_SESSION_BUS_ADDRESS'):
    sys.exit('Run from a terminal in your GNOME session.')
if not args.preview and not args.undo and 'gnome' not in os.getenv('XDG_CURRENT_DESKTOP','').lower():
    sys.exit('This style is for Ubuntu GNOME. Use --preview elsewhere.')
os.umask(0o077)
home = Path.home()
state = Path(os.getenv('XDG_STATE_HOME') or home/'.local/state')/'last-train'/'original.json'
source = Gio.SettingsSchemaSource.get_default()
def settings(name):
    schema = source.lookup(name, True)
    if not schema and name.startswith('org.gnome.shell.extensions.'):
        for ext in ('ubuntu-dock@ubuntu.com','dash-to-dock@micxgx.gmail.com','ding@rastersoft.com'):
            directory=Path('/usr/share/gnome-shell/extensions')/ext/'schemas'
            if (directory/'gschemas.compiled').exists():
                schema=Gio.SettingsSchemaSource.new_from_directory(str(directory),source,False).lookup(name,False)
                if schema: break
    if not schema or not schema.get_path():
        return None
    return Gio.Settings.new_full(schema,None,None)

def restore(data):
    pending = {}
    for group, values in data.items():
        s = settings(group)
        for key, old in values.items():
            if not s or key not in s.props.settings_schema.list_keys() or not s.is_writable(key):
                pending.setdefault(group,{})[key] = old
                continue
            if old is None:
                s.reset(key)
            else:
                v = GLib.Variant.parse(s.get_value(key).get_type(),old,None,None)
                if not s.set_value(key,v):
                    pending.setdefault(group,{})[key] = old
    Gio.Settings.sync()
    return pending

def save(data):
    state.parent.mkdir(parents=True,exist_ok=True)
    tmp = state.with_suffix('.tmp')
    tmp.write_text(json.dumps(data,indent=2)+'\n')
    tmp.replace(state)

if args.undo:
    if not state.exists():
        sys.exit('No saved desktop settings to restore.')
    pending = restore(json.loads(state.read_text()))
    if pending:
        save(pending)
        sys.exit('Some settings are locked or unavailable. Remaining backup: '+str(state))
    state.unlink()
    print('Restored original appearance.')
    sys.exit(0)

interface='org.gnome.desktop.interface'
background='org.gnome.desktop.background'
dock='org.gnome.shell.extensions.dash-to-dock'
plan=[]
def group(name,values):
    s=settings(name)
    if not s:
        print('Unavailable:',name)
        return
    schema=s.props.settings_schema
    for key,val in values.items():
        if not schema.has_key(key) or not s.is_writable(key):
            print('Skipped:',key)
            continue
        spec=schema.get_key(key)
        v=GLib.Variant(spec.get_value_type().dup_string(),val)
        if not spec.range_check(v):
            print('Unsupported value:',key,val)
            continue
        print(name.split('.')[-1], key, '→',val)
        if v != s.get_value(key):
            plan.append((name,s,key,v))

import tempfile, tarfile, zipfile, urllib.request, urllib.parse, io
import gi
gi.require_version('GdkPixbuf','2.0')
from gi.repository import GdkPixbuf
data=Path(os.getenv('XDG_DATA_HOME') or home/'.local/share')
roots=[home/'.icons',data/'icons',home/'.local/share/icons',Path('/usr/local/share/icons'),Path('/usr/share/icons')]
errors=[]
def fetch(url):
    req=urllib.request.Request(url,headers={'User-Agent':'Ubuntu-Desktop-Style/1'})
    with urllib.request.urlopen(req,timeout=60) as r:
        b=r.read(96*1024*1024+1)
    if len(b)>96*1024*1024: raise ValueError('Oversized download')
    return b

def put(path,content):
    path.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=path.parent) as tmp:
        f=Path(tmp)/'new'
        f.write_bytes(content)
        f.replace(path)

def families():
    if not shutil.which('fc-list'): return set()
    raw=subprocess.check_output(['fc-list','--format=%{family}\\n'],text=True)
    return {name.strip() for line in raw.splitlines() for name in line.split(',')}

def install_font(name):
    dest=data/'fonts'/'LastTrain'/name
    files={}
    if name=='GoMono Nerd Font Mono':
        b=fetch('https://github.com/ryanoasis/nerd-fonts/releases/latest/download/GoMono.zip')
        with zipfile.ZipFile(io.BytesIO(b)) as z:
            for f in z.infolist():
                base=Path(f.filename).name
                if base.startswith('GoMonoNerdFontMono-') and base.endswith('.ttf') and f.file_size<24000000:
                    files[base]=z.read(f)
    else:
        stem,axes=('Inter','opsz,wght') if name=='Inter' else ('STIXTwoText','wght')
        for suffix in ('','-Italic'):
            filename=f'{stem}{suffix}[{axes}].ttf'
            url='https://raw.githubusercontent.com/google/fonts/main/ofl/'+stem.lower()+'/'+urllib.parse.quote(filename)
            files[filename]=fetch(url)
    if not files or any(b[:4] not in (b'\x00\x01\x00\x00',b'OTTO') for b in files.values()):
        raise ValueError('Invalid font archive')
    for filename,b in files.items(): put(dest/filename,b)
    subprocess.run(['fc-cache','-f',str(dest)],check=True)
    if name not in families(): raise ValueError('Fontconfig did not detect '+name)

bibata='Bibata-Modern-Classic'
def install_cursor():
    target=data/'icons'/bibata
    b=fetch('https://github.com/ful1e5/Bibata_Cursor/releases/download/v2.0.7/'+bibata+'.tar.xz')
    target.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=target.parent) as tmp:
        with tarfile.open(fileobj=io.BytesIO(b),mode='r:xz') as tar:
            if not hasattr(tarfile,'data_filter'): raise ValueError('Python tar safety filter unavailable')
            if sum(m.size for m in tar.getmembers())>256*1024*1024: raise ValueError('Oversized cursor archive')
            tar.extractall(tmp,filter='data')
        src=Path(tmp)/bibata
        if src.is_symlink() or not (src/'cursors/left_ptr').is_file(): raise ValueError('Unexpected cursor archive')
        if target.exists(): raise ValueError('Incomplete existing theme at '+str(target))
        src.rename(target)

scenes={'last-train':'examples/Last-Train.png','winter-bell':'wallpapers/Winter-Bell.png',
        'ferry-lights':'wallpapers/Ferry-Lights.png','winter-bell-wide':'wallpapers/Winter-Bell-Wide.png',
        'ferry-lights-wide':'wallpapers/Ferry-Lights-Wide.png'}
def artwork(rel):
    repo='zattyt/personal-design'
    for root in [os.getenv('PERSONAL_DESIGN_DIR'),Path.cwd(),Path.cwd()/'personal-design',home/'personal-design',
                 home/'Documents/personal-design',home/'dotfiles/personal-design',home/'.dotfiles/personal-design']:
        if root and (Path(root)/rel).is_file():
            content=(Path(root)/rel).read_bytes()
            if content.startswith(b'\x89PNG'): return content
    if shutil.which('gh'):
        r=subprocess.run(['gh','api','-H','Accept: application/vnd.github.raw+json','repos/'+repo+'/contents/'+rel],
                         stdout=subprocess.PIPE,stderr=subprocess.DEVNULL,timeout=90)
        if r.returncode==0 and r.stdout.startswith(b'\x89PNG'): return r.stdout
    if shutil.which('git'):
        env=dict(os.environ,GIT_TERMINAL_PROMPT='0',GIT_LFS_SKIP_SMUDGE='1')
        env.setdefault('GIT_SSH_COMMAND','ssh -o BatchMode=yes -o ConnectTimeout=10')
        for remote in ('https://github.com/'+repo+'.git','git@github.com:'+repo+'.git'):
            with tempfile.TemporaryDirectory() as tmp:
                def git(*cmd):
                    return subprocess.run(['git','-C',tmp,*cmd],env=env,stdout=subprocess.PIPE,
                                          stderr=subprocess.DEVNULL,timeout=120,stdin=subprocess.DEVNULL)
                if git('clone','--quiet','--depth=1','--filter=blob:none','--no-checkout',remote,'.').returncode: continue
                r=git('show','HEAD:'+rel)
                if r.returncode==0 and r.stdout.startswith(b'\x89PNG'): return r.stdout
    raise ValueError('Private repository unavailable. Sign in with gh or set PERSONAL_DESIGN_DIR to your local checkout.')

def validate_picture(b):
    if not b.startswith((b'\x89PNG\r\n\x1a\n',b'\xff\xd8\xff')): raise ValueError('Expected PNG or JPEG')
    loader=GdkPixbuf.PixbufLoader.new()
    loader.write(b)
    loader.close()
    if not loader.get_pixbuf(): raise ValueError('Cannot decode wallpaper')

def attempt(label,fn):
    if args.preview:
        print('Would install or fetch:',label)
        return
    print('Preparing:',label,flush=True)
    try: fn()
    except Exception as e:
        errors.append(label)
        print('Skipped',label,'-',e,file=sys.stderr)

AYU=["{\n  \"name\": \"Ayu Dark\",\n  \"version\": \"1.0.0\",\n  \"minAppVersion\": \"1.6.0\",\n  \"author\": \"zattyt\"\n}\n","/* Ayu Dark | Work Neovim + tmux\n   Dark mode only. Obsidian keeps control of font sizes and user font overrides. */\nbody.theme-dark {\n  --aw-ink: #0a0e14;\n  --aw-paper: #b3b1ad;\n  --aw-float: #111821;\n  --aw-line: #131b24;\n  --aw-bar: #151d27;\n  --aw-guide: #303946;\n  --aw-border: #4d5566;\n  --aw-selection: #273747;\n  --aw-selected: #ebebe6;\n  --aw-comment: #818b96;\n  --aw-number: #75808d;\n  --aw-normal: #e6b450;\n  --aw-insert: #c2d94c;\n  --aw-visual: #cb9ff8;\n  --aw-replace: #f07178;\n  --aw-command: #ff8f40;\n  --aw-terminal: #95e6cb;\n  --aw-info: #59c2ff;\n\n  --color-base-00: var(--aw-ink);\n  --color-base-05: var(--aw-float);\n  --color-base-10: var(--aw-line);\n  --color-base-20: var(--aw-bar);\n  --color-base-25: #19212b;\n  --color-base-30: var(--aw-guide);\n  --color-base-35: #3b4653;\n  --color-base-40: var(--aw-border);\n  --color-base-50: var(--aw-number);\n  --color-base-60: var(--aw-comment);\n  --color-base-70: #9da6b0;\n  --color-base-100: var(--aw-paper);\n  --background-primary: var(--aw-ink);\n  --background-primary-alt: var(--aw-line);\n  --background-secondary: var(--aw-float);\n  --background-secondary-alt: var(--aw-bar);\n  --background-modifier-hover: #19212b;\n  --background-modifier-border: var(--aw-guide);\n  --background-modifier-border-focus: var(--aw-normal);\n  --text-normal: var(--aw-paper);\n  --text-muted: #9da6b0;\n  --text-faint: var(--aw-comment);\n  --text-selection: var(--aw-selection);\n  --text-highlight-bg: rgba(230,180,80,.24);\n  --text-on-accent: var(--aw-ink);\n  --text-on-accent-inverted: var(--aw-selected);\n  --color-accent: var(--aw-normal);\n  --color-accent-1: var(--aw-normal);\n  --color-accent-2: #ffca68;\n  --interactive-accent: var(--aw-normal);\n  --interactive-accent-hover: #ffca68;\n  --caret-color: var(--aw-normal);\n  --color-red-rgb: 240,113,120;\n  --color-orange-rgb: 255,143,64;\n  --color-yellow-rgb: 230,180,80;\n  --color-green-rgb: 194,217,76;\n  --color-cyan-rgb: 149,230,203;\n  --color-blue-rgb: 89,194,255;\n  --color-purple-rgb: 203,159,248;\n  --color-red: var(--aw-replace);\n  --color-orange: var(--aw-command);\n  --color-yellow: var(--aw-normal);\n  --color-green: var(--aw-insert);\n  --color-cyan: var(--aw-terminal);\n  --color-blue: var(--aw-info);\n  --color-purple: var(--aw-visual);\n  --text-error: var(--aw-replace);\n  --text-success: var(--aw-insert);\n  --text-warning: var(--aw-command);\n\n  /* Chrome */\n  --divider-color: var(--aw-border);\n  --divider-color-hover: var(--aw-normal);\n  --tab-container-background: var(--aw-ink);\n  --tab-background-active: var(--aw-bar);\n  --tab-text-color: var(--aw-comment);\n  --tab-text-color-focused: var(--aw-paper);\n  --tab-text-color-active: var(--aw-selected);\n  --tab-text-color-focused-active: var(--aw-selected);\n  --status-bar-background: var(--aw-bar);\n  --status-bar-text-color: var(--aw-paper);\n  --status-bar-radius: 0;\n  --nav-item-color-active: var(--aw-selected);\n  --nav-item-background-active: var(--aw-selection);\n  --nav-item-weight-active: 600;\n  --indentation-guide-color: var(--aw-guide);\n  --indentation-guide-color-active: var(--aw-normal);\n  --icon-color-active: var(--aw-normal);\n  --icon-color-focused: var(--aw-normal);\n  --graph-node: var(--aw-paper);\n  --graph-node-focused: var(--aw-normal);\n  --graph-node-tag: var(--aw-visual);\n  --graph-node-attachment: var(--aw-terminal);\n  --graph-line: var(--aw-border);\n\n  /* Markdown. Levels 2 through 6 follow the work nesting palette. */\n  --inline-title-color: var(--aw-selected);\n  --h1-color: var(--aw-normal);\n  --h2-color: #d6b477;\n  --h3-color: #84b5cf;\n  --h4-color: #aabc78;\n  --h5-color: #c2a1d5;\n  --h6-color: #d38f85;\n  --bold-color: var(--aw-selected);\n  --italic-color: #c7c7c3;\n  --link-color: var(--aw-info);\n  --link-color-hover: #a7dfff;\n  --link-external-color: var(--aw-terminal);\n  --link-external-color-hover: #bcf8e6;\n  --link-unresolved-color: var(--aw-replace);\n  --tag-color: var(--aw-visual);\n  --tag-background: rgba(203,159,248,.11);\n  --tag-radius: 4px;\n  --list-marker-color: var(--aw-normal);\n  --checkbox-color: var(--aw-insert);\n  --checkbox-marker-color: var(--aw-ink);\n  --checkbox-border-color: var(--aw-number);\n  --checklist-done-color: var(--aw-comment);\n  --blockquote-border-color: var(--aw-normal);\n  --table-border-color: var(--aw-guide);\n  --table-header-background: var(--aw-bar);\n  --table-header-color: var(--aw-terminal);\n  --table-row-alt-background: var(--aw-float);\n  --callout-radius: 5px;\n  --callout-border-width: 0 0 0 3px;\n  --callout-border-opacity: .85;\n\n  /* Shatur/neovim-ayu dark, with the work comment override */\n  --font-monospace-theme: \"GoMono Nerd Font Mono\", \"Go Mono\", Menlo, Consolas, monospace;\n  --code-background: var(--aw-float);\n  --code-normal: var(--aw-paper);\n  --code-comment: var(--aw-comment);\n  --code-function: #ffb454;\n  --code-important: var(--aw-replace);\n  --code-keyword: var(--aw-command);\n  --code-operator: #f29668;\n  --code-property: var(--aw-info);\n  --code-punctuation: var(--aw-paper);\n  --code-string: var(--aw-insert);\n  --code-tag: #39bae6;\n  --code-value: #ffee99;\n  --code-radius: 5px;\n  --code-inline-radius: 3px;\n}\nbody.theme-dark ::selection {\n  background-color: var(--aw-selection);\n  color: var(--aw-selected);\n}\nbody.theme-dark :is(.modal, .prompt, .menu, .suggestion-container) {\n  background-color: var(--aw-float);\n  border-color: var(--aw-normal);\n  color: #c7c7c3;\n}\nbody.theme-dark .suggestion-item.is-selected {\n  background: var(--aw-selection);\n  color: var(--aw-selected);\n}\nbody.theme-dark .nav-file-title.is-active {\n  box-shadow: inset 2px 0 var(--aw-normal);\n}\nbody.theme-dark .status-bar-item:first-child { color: var(--aw-terminal); }\nbody.theme-dark .status-bar-item:last-child { color: var(--aw-visual); }\nbody.theme-dark .markdown-rendered :not(pre) > code,\nbody.theme-dark .markdown-source-view.mod-cm6 .cm-inline-code:not(.cm-formatting) {\n  color: var(--aw-terminal);\n}\nbody.theme-dark .markdown-source-view.mod-cm6 .cm-lineNumbers .cm-gutterElement {\n  color: var(--aw-number);\n}\nbody.theme-dark .markdown-source-view.mod-cm6 .cm-lineNumbers .cm-gutterElement.cm-activeLineGutter {\n  color: var(--aw-normal);\n  font-weight: 700;\n}\nbody.theme-dark .markdown-source-view.mod-cm6 .cm-focused .cm-line.cm-active:not(.HyperMD-codeblock,.HyperMD-table-row,.HyperMD-quote,.HyperMD-callout) {\n  background-color: var(--aw-line);\n}\nbody.theme-dark .markdown-rendered .token.regex { color: var(--aw-terminal); }\nbody.theme-dark .markdown-rendered .token.class-name { color: var(--aw-info); }\n\n/* Keep mobile navigation and sidebar tabs native. */\nbody.theme-dark:not(.is-mobile) .mod-root .workspace-tabs.mod-active .workspace-tab-header.is-active {\n  --tab-background-active: var(--aw-normal);\n  --tab-text-color-focused-active-current: var(--aw-ink);\n  --tab-text-color-focused-active: var(--aw-ink);\n  --tab-text-color-active: var(--aw-ink);\n  --icon-color: var(--aw-ink);\n  --icon-color-hover: var(--aw-ink);\n  background-color: var(--aw-normal);\n  color: var(--aw-ink);\n  font-weight: 700;\n}\nbody.theme-dark:not(.is-mobile) .mod-root .workspace-tabs.mod-active .workspace-tab-header.is-active\n:is(.workspace-tab-header-inner-title,.workspace-tab-header-inner-icon,.workspace-tab-header-inner-close-button) {\n  color: var(--aw-ink);\n}\n"]
import hashlib, datetime, re
config=Path(os.getenv('XDG_CONFIG_HOME') or home/'.config')
vault=home/'Documents'/'localVault'
backup=state.parent/'backups'/datetime.datetime.now().strftime('%Y%m%d-%H%M%S-%f')
app_id='md.obsidian.Obsidian'
flat_config=home/'.var/app'/app_id/'config/obsidian'
bin_dir=home/'.local/bin'
os.environ['PATH']=str(bin_dir)+os.pathsep+os.environ['PATH']

def run(*cmd,**opts):
    return subprocess.run(list(map(str,cmd)),check=True,**opts)

def preserve(path):
    if not path.exists() and not path.is_symlink(): return
    dst=backup/str(path).lstrip('/')
    dst.parent.mkdir(parents=True,exist_ok=True)
    shutil.move(str(path),str(dst))
    print('Backed up:',dst)

def link(src,dst):
    if not src.exists(): raise FileNotFoundError(src)
    if dst.resolve()==src.resolve(): return
    dst.parent.mkdir(parents=True,exist_ok=True)
    preserve(dst)
    dst.symlink_to(src,target_is_directory=src.is_dir())
    print('Linked',dst)

def write(path,content):
    if isinstance(content,str): content=content.encode()
    if path.is_file() and path.read_bytes()==content: return
    preserve(path)
    put(path,content)

def read_json(path):
    obj=json.loads(path.read_text()) if path.is_file() else {}
    if not isinstance(obj,dict): raise ValueError('Unexpected JSON at '+str(path))
    return obj

def json_save(path,obj):
    write(path,json.dumps(obj,indent=2,ensure_ascii=False)+'\n')

def checkout(name,envkey,candidates,marker):
    if os.getenv(envkey):
        candidates=[Path(os.environ[envkey]).expanduser().resolve()]
    for root in candidates:
        if (root/marker).exists(): return root
    if os.getenv(envkey): raise ValueError('Check '+envkey+' for '+marker)
    target=home/name
    if target.exists() and (not target.is_dir() or any(target.iterdir())):
        raise ValueError('Existing folder lacks '+marker+'. Set '+envkey+' to your checkout.')
    slug='zattyt/'+name
    options=[]
    if shutil.which('gh'): options.append(['gh','repo','clone',slug,target,'--','--depth=1'])
    for url in ('https://github.com/'+slug+'.git','git@github.com:'+slug+'.git'):
        options.append(['git','clone','--depth=1',url,target])
    env=dict(os.environ,GIT_TERMINAL_PROMPT='0')
    env.setdefault('GIT_SSH_COMMAND','ssh -o BatchMode=yes -o ConnectTimeout=10')
    for cmd in options:
        if subprocess.run(cmd,env=env,stdin=subprocess.DEVNULL).returncode==0:
            if (target/marker).exists(): return target
            break
    raise RuntimeError('Cannot read '+slug+'. Authenticate GitHub or set '+envkey+' to a local checkout.')

def have_flat():
    return shutil.which('flatpak') and subprocess.run(['flatpak','info',app_id],
        stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL).returncode==0

def apt_apps():
    packages=[pkg for exe,pkg in [('git','git'),('tmux','tmux'),('zsh','zsh'),('ghostty','ghostty'),
              ('xdg-terminal-exec','xdg-terminal-exec'),('rg','ripgrep'),('make','make'),('cc','build-essential'),
              ('wl-copy','wl-clipboard')] if not shutil.which(exe)]
    if not shutil.which('obsidian') and not shutil.which('flatpak'): packages.append('flatpak')
    if packages:
        print('Installing Ubuntu packages:',*packages,flush=True)
        run('sudo','apt-get','update')
        run('sudo','apt-get','install','-y',*packages)

def neovim():
    def supported(exe):
        if not exe: return False
        result=subprocess.run([exe,'--version'],capture_output=True,text=True)
        m=re.search(r'NVIM v(\d+)\.(\d+)',result.stdout)
        return result.returncode==0 and m and tuple(map(int,m.groups()))>=(0,12)
    if supported(shutil.which('nvim')): return
    machine=subprocess.check_output(['dpkg','--print-architecture'],text=True).strip()
    arch={'amd64':'x86_64','arm64':'arm64'}[machine]
    name='nvim-linux-'+arch
    release=json.loads(fetch('https://api.github.com/repos/neovim/neovim/releases/latest'))
    asset=next((a for a in release['assets'] if a['name']==name+'.tar.gz'),None)
    if not asset: raise RuntimeError('No Neovim binary for '+arch)
    blob=fetch(asset['browser_download_url'])
    if 'sha256:'+hashlib.sha256(blob).hexdigest()!=asset.get('digest'):
        raise ValueError('Missing or mismatched Neovim release digest')
    root=data/'last-train'/'neovim'
    root.mkdir(parents=True,exist_ok=True)
    dest=root/(name+'-'+hashlib.sha256(blob).hexdigest()[:16])
    if not dest.exists():
        with tempfile.TemporaryDirectory(dir=root) as t:
            with tarfile.open(fileobj=io.BytesIO(blob),mode='r:gz') as tar:
                tar.extractall(t,filter='data')
            if not supported(Path(t)/name/'bin/nvim'): raise RuntimeError('Need Neovim 0.12 or newer')
            (Path(t)/name).rename(dest)
    link(dest/'bin/nvim',bin_dir/'nvim')

def set_login_shell():
    # SHELL describes the current session and may be overridden by .zshrc.
    import pwd
    uid=os.getuid()
    account=pwd.getpwuid(uid)
    allowed={line.partition('#')[0].strip() for line in Path('/etc/shells').read_text().splitlines()}
    target=next((p for p in ('/usr/bin/zsh','/bin/zsh')
                 if p in allowed and Path(p).is_file() and os.access(p,os.X_OK)),None)
    if not target:
        raise RuntimeError('No executable Ubuntu Zsh listed in /etc/shells. Login shell unchanged.')
    def active():
        return Path(pwd.getpwuid(uid).pw_shell).resolve()==Path(target).resolve()
    if active():
        print('Zsh is already your login shell.')
        return
    run('sudo','/usr/bin/chsh','-s',target,account.pw_name)
    if not active(): raise RuntimeError('Could not verify the login shell change.')
    print('Zsh is now your login shell. Log out of Ubuntu and back in to start a new login session.')

def shell_profile():
    dots=checkout('dotfiles','DOTFILES_DIR',[home/'dotfiles',home/'.dotfiles'],'shared/nvim/init.lua')
    profile=dots/'cachy/workstation'
    ws=profile/'.config/zain-workstation'
    dest=home/'.config/zain-workstation'
    rc=profile/'.zshrc'
    for item in (rc,ws/'starship.toml',dots/'workstation.py',dots/'dependencies.json',dots/'shared/nvim/init.lua'):
        if not item.is_file(): raise FileNotFoundError(item)
    run('zsh','-n',rc)
    # Only use the repository's plugin action. It checks pinned revisions and
    # leaves existing checkouts alone. Never call its Arch package installer.
    run('/usr/bin/python3','-B',dots/'workstation.py','cachy','plugins',cwd=dots)
    if not shutil.which('starship') or not shutil.which('fzf'):
        raise RuntimeError('Starship and fzf are required for this Zsh profile.')
    # Merge the Linux profile into the existing workstation directory, which
    # also contains the tmux helpers. Preserve unrelated local files.
    for src in sorted(ws.rglob('*')):
        if src.relative_to(ws).parts[0] not in ("starship.toml","workstation.inc","yazi","lazygit","cheats","bin","run-tests.py"): continue
        if src.is_symlink() or src.is_file():
            link(src,dest/src.relative_to(ws))
    link(dots/'shared/nvim',config/'workstation-nvim')
    for alias,ubuntu in [('fd','fdfind'),('bat','batcat')]:
        if not shutil.which(alias) and shutil.which(ubuntu):
            link(Path(shutil.which(ubuntu)),bin_dir/alias)
    link(rc,home/'.zshrc')
    set_login_shell()
    print('Linked Zsh and Carbonfox Starship. Start a new Ghostty window to load them.')

def shell_packages():
    names={'starship':'starship','fzf':'fzf','eza':'eza','zoxide':'zoxide','delta':'git-delta'}
    packages=[pkg for exe,pkg in names.items() if not shutil.which(exe)]
    for alias,ubuntu,pkg in [('fd','fdfind','fd-find'),('bat','batcat','bat')]:
        if not (shutil.which(alias) or shutil.which(ubuntu)): packages.append(pkg)
    if packages:
        run('sudo','apt-get','update')
        run('sudo','apt-get','install','-y',*packages)

def ghostty_frame(source_file=None):
    # Local wrapper keeps the Git-managed Ghostty config read-only.
    folder=config/'ghostty'
    live=folder/'config.ghostty'
    wrapper=folder/'last-train.ghostty'
    original=folder/'last-train-base.ghostty'
    css=folder/'last-train.css'
    if folder.is_symlink():
        raise RuntimeError('Refusing to write a generated style into a linked Ghostty directory.')
    active=live.is_symlink() and live.resolve()==wrapper.resolve()
    if not source_file:
        if active:
            source_file=original.resolve()
        elif live.is_symlink():
            source_file=live.resolve()
        elif not live.exists() and not args.desktop_only:
            return
        elif args.identity!='last-train':
            return
        else:
            raise RuntimeError('Run the full setup once to link your personal Ghostty configuration.')
    if not source_file.is_file(): raise FileNotFoundError(source_file)
    if args.identity!='last-train':
        if active: live.unlink()
        link(source_file,live)
        return
    link(source_file,original)
    write(css,'/* Last Train | floating Ghostty windows only */\n'
              'window.csd:not(.maximized):not(.fullscreen):not(.tiled) {\n'
              '  border-radius: 12px;\n'
              '  box-shadow: 0 0 0 1px #ff9182, 0 8px 22px rgba(0,0,0,0.32);\n'
              '}\n')
    write(wrapper,'config-file = '+str(source_file)+'\ngtk-custom-css = '+str(css)+'\n')
    if not active and live.is_symlink() and live.resolve()==source_file.resolve(): live.unlink()
    link(wrapper,live)

def apply_dots():
    dots=checkout('dotfiles','DOTFILES_DIR',[home/'dotfiles',home/'.dotfiles'],'shared/nvim/init.lua')
    profile=dots/'cachy/workstation'
    mapping=[(profile/'.config/ghostty/config.ghostty',config/'ghostty/config.ghostty'),
             (profile/'.tmux.conf',home/'.tmux.conf'),(dots/'shared/nvim',config/'nvim')]
    for helper in ('ts','ws'):
        mapping.append((dots/'shared/bin'/helper,config/'zain-workstation/bin'/helper))
    for src,dst in mapping:
        if not src.exists(): raise FileNotFoundError(src)
    ghostty_frame(mapping[0][0])
    for src,dst in mapping[1:]: link(src,dst)
    if not shutil.which('ghostty'): raise RuntimeError('Ghostty unavailable')
    desktop='com.mitchellh.ghostty.desktop'
    entries=[data/'applications',Path('/usr/local/share/applications'),Path('/usr/share/applications')]
    if not any((d/desktop).is_file() for d in entries):
        desktop=next((f.name for d in entries for f in d.glob('*ghostty*.desktop')),None)
        if not desktop: raise RuntimeError('Ghostty desktop launcher missing')
    for filename in ['xdg-terminals.list','ubuntu-xdg-terminals.list','gnome-xdg-terminals.list']:
        target=config/filename
        old=target.read_text().splitlines() if target.is_file() else []
        write(target,'\n'.join([desktop]+[x for x in old if x.strip() not in (desktop,'-'+desktop)])+'\n')
    group('org.gnome.desktop.default-applications.terminal',{'exec':'ghostty','exec-arg':'-e'})
    print('Ghostty set for XDG terminal requests. Open Neovim once online to initialize vim.pack.')

def obsidian():
    if shutil.which('obsidian'): return
    if not have_flat():
        run('flatpak','remote-add','--user','--if-not-exists','flathub','https://flathub.org/repo/flathub.flatpakrepo')
        run('flatpak','install','--user','-y','flathub',app_id)
    if not have_flat(): raise RuntimeError('Obsidian installation not detected')

def design_files():
    roots=[home/'personal-design',home/'dotfiles/personal-design',home/'.dotfiles/personal-design',
           home/'Documents/personal-design',Path.cwd()/'personal-design']
    if os.getenv('DOTFILES_DIR'): roots.insert(0,Path(os.environ['DOTFILES_DIR']).expanduser()/'personal-design')
    design=checkout('personal-design','PERSONAL_DESIGN_DIR',roots,'obsidian/snippets/Note-Layout.css')
    os.environ['PERSONAL_DESIGN_DIR']=str(design)
    snippets=sorted((design/'obsidian/snippets').glob('*.css'))
    outdated={'Workspace-Explorer','Workspace-Palette-Switcher-Search'}
    snippets=[p for p in snippets if p.stem not in outdated]
    settings_dir=vault/'.obsidian'
    appearance=settings_dir/'appearance.json'
    editor=settings_dir/'app.json'
    a=read_json(appearance)
    e=read_json(editor)
    a.update(theme='obsidian',cssTheme='Ayu Dark',interfaceFontFamily='STIX Two Text, Inter',
             textFontFamily='STIX Two Text, GoMono Nerd Font Mono, Inter, JetBrainsMono Nerd Font',
             monospaceFontFamily='GoMono Nerd Font Mono',baseFontSize=14,showRibbon=True,translucency=True)
    a['enabledCssSnippets']=list(dict.fromkeys([x for x in a.get('enabledCssSnippets',[]) if x not in outdated]
                                            +[p.stem for p in snippets]))
    e.update(readableLineLength=False,showInlineTitle=False,showLineNumber=False,
             showIndentGuide=False,alwaysUpdateLinks=True)
    for filename,content in zip(('manifest.json','theme.css'),AYU):
        write(settings_dir/'themes/Ayu Dark'/filename,content)
    for p in snippets: write(settings_dir/'snippets'/p.name,p.read_bytes())
    json_save(appearance,a)
    json_save(editor,e)
    print('Ayu Dark and',len(snippets),'snippets applied to',vault)

def register():
    if shutil.which('obsidian'):
        registry=config/'obsidian/obsidian.json'
        if '/snap/' in shutil.which('obsidian'):
            registry=home/'snap/obsidian/current/.config/obsidian/obsidian.json'
    elif have_flat():
        registry=flat_config/'obsidian.json'
        run('flatpak','override','--user','--filesystem='+str(vault),app_id)
    else: raise RuntimeError('Open '+str(vault)+' as a vault after installing Obsidian.')
    prefs=read_json(registry)
    vaults=prefs.setdefault('vaults',{})
    if not any(item.get('path')==str(vault) for item in vaults.values()):
        import secrets
        item={'path':str(vault)}
        if not vaults: item['open']=True
        vaults[secrets.token_hex(8)]=item
        json_save(registry,prefs)
    print('Registered',vault)

def obsidian_running():
    for proc in Path('/proc').glob('[0-9]*'):
        try:
            if proc.stat().st_uid==os.getuid() and (proc/'comm').read_text().strip().lower()=='obsidian':
                return True
        except OSError:
            continue
    return False

if args.desktop_only:
    print('Skipping app, login shell and vault setup.')
elif args.preview:
    print('Would install missing Ghostty, tmux, Zsh, Neovim 0.12+, and Obsidian (Flatpak).')
    print('Would install Starship and navigation dependencies, link your Linux .zshrc,')
    print('and install missing Zinit, completions, fzf-tab, autosuggestions and syntax highlighting from your lockfile.')
    print('Would set your Ubuntu account login shell to Zsh if needed after configuring the shell.')
    print('Would link Linux Ghostty, tmux and shared Neovim configs from zattyt/dotfiles, set the XDG terminal,')
    print('and apply Ayu Dark and personal-design snippets to',vault)
else:
    if obsidian_running():
        sys.exit('Close Obsidian before applying settings.')
    attempt('Ubuntu packages',apt_apps)
    attempt('Neovim',neovim)
    attempt('Personal dotfiles and default terminal',apply_dots)
    attempt('Starship and Zsh navigation dependencies',shell_packages)
    attempt('Zsh, Starship and pinned plugins',shell_profile)
    attempt('Obsidian',obsidian)
    vault.mkdir(parents=True,exist_ok=True)
    attempt('Obsidian appearance',design_files)
    attempt('Local vault registration',register)

EXT_CODE=r'''import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import Meta from 'gi://Meta';
import Shell from 'gi://Shell';
import St from 'gi://St';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as Modal from 'resource:///org/gnome/shell/ui/modalDialog.js';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

const manager = () => global.workspace_manager;
const desk = () => manager().get_active_workspace();
const focus = () => global.display.focus_window;
const labels = ['Terminal','Browser','Notes','Workspace','Scratch'];
const normal = w => w && w.get_window_type()===Meta.WindowType.NORMAL &&
    !w.is_on_all_workspaces() && !w.is_fullscreen() && !w.minimized && w.allows_resize();
function boxes(a,n,g) {
    if (!n) return [];
    const cols=Math.min(n,Math.ceil(Math.sqrt(n*a.width/a.height/1.55)));
    const rows=Math.ceil(n/cols);
    return Array.from({length:n},(_,i)=>{
        const row=Math.floor(i/cols), col=i%cols, count=Math.min(n-row*cols,cols);
        const w=(a.width-g)/count, h=(a.height-g)/rows;
        return [Math.round(a.x+g+col*w), Math.round(a.y+g+row*h),
            Math.max(1,Math.floor(w-g)),Math.max(1,Math.floor(h-g))];
    });
}
function place(w,[x,y,width,height]) {
    if(w.get_maximize_flags()) w.unmaximize();
    w.move_resize_frame(false,x,y,width,height);
}
function score(query,name) {
    name=name.toLowerCase();
    if (!query) return 0;
    if (name.includes(query)) return name.indexOf(query);
    let i=-1;
    for(const c of query) {
        i=name.indexOf(c,i+1);
        if(i<0) return Infinity;
    }
    return 100+i;
}
function calculate(s) {
    if(!/^[\d. +*/()-]{1,90}$/.test(s)) return null;
    const t=s.match(/(?:\d+\.?\d*|\.\d+|[^\s])/g)??[];
    let i=0;
    function value() {
        if(t[i]==='-'){i++;return -value();}
        if(t[i]==='('){i++;const v=sum();return t[i++]===')'?v:NaN;}
        return Number(t[i++]);
    }
    function product(){let x=value();while(['*','/'].includes(t[i])) x=t[i++]==='*'?x*value():x/value();return x;}
    function sum(){let x=product();while(['+','-'].includes(t[i])) x=t[i++]==='+'?x+product():x-product();return x;}
    const v=sum();
    return i===t.length && Number.isFinite(v)?String(Number(v.toPrecision(12))):null;
}
export default class Desktop extends Extension {
    enable() {
        this.p=JSON.parse(new TextDecoder().decode(this.dir.get_child('identity.json').load_contents(null)[1]));
        this.bindings=[]; this.signals=[]; this.floating=new WeakSet(); this.auto=false;
        this.keys=this.getSettings();
        this.previous=Main.panel.get_style();
        Main.panel.set_style('background-color: '+this.p.bg+'; border-radius: 10px; margin: 2px 6px; color: #f2f4f8;');
        this.strip=new St.BoxLayout({style:'spacing: 3px;'});
        Main.panel._leftBox.insert_child_at_index(this.strip,0);
        this.buttons=[];
        const add=(label,description,fn)=>{
            const b=new St.Button({label,accessible_name:description,can_focus:true,style:'padding: 0 8px;'});
            this.strip.add_child(b); b.connect('clicked',fn); return b;
        };
        add('Search','Open launcher',()=>this.launcher());
        labels.forEach((label,i)=>this.buttons.push(add(String(i+1),label,()=>this.switchTo(i))));
        this.toggle=add('Float','Toggle automatic tiling',()=>this.toggleTile());
        const observe=(obj,name,cb)=>this.signals.push([obj,obj.connect(name,cb)]);
        observe(manager(),'active-workspace-changed',()=>{this.paint();this.queue();});
        for (const event of ['map','destroy','minimize','unminimize'])
            observe(global.window_manager,event,()=>this.queue());
        observe(Main.layoutManager,'monitors-changed',()=>this.queue());
        this.paint();
        const actions={
            launcher:()=>this.launcher(),tile:()=>this.toggleTile(),float:()=>this.floatWindow(),
            terminal:()=>this.onDesk(0,'com.mitchellh.ghostty.desktop'),
            notes:()=>this.onDesk(2,'md.obsidian.Obsidian.desktop','obsidian.desktop','obsidian_obsidian.desktop'),
            browser:()=>{this.switchTo(1);Gio.AppInfo.get_default_for_uri_scheme('https')?.launch([],null);},
            files:()=>this.uri(Gio.File.new_for_path(GLib.get_home_dir()).get_uri()),
            full:()=>{const w=focus(); if(w) w.is_fullscreen()?w.unmake_fullscreen():w.make_fullscreen();},
        };
        labels.forEach((_,i)=>{
            actions['desk-'+(i+1)]=()=>this.switchTo(i);
            actions['send-'+(i+1)]=()=>{focus()?.change_workspace_by_index(i,false);this.switchTo(i);};
        });
        for(const key of ['h','j','k','l']){
            actions['focus-'+key]=()=>this.direction(key,false);
            actions['move-'+key]=()=>this.direction(key,true);
        }
        for(const [key,fn] of Object.entries(actions)){
            try {
                Main.wm.addKeybinding(key,this.keys,Meta.KeyBindingFlags.NONE,Shell.ActionMode.NORMAL,fn);
                this.bindings.push(key);
            }catch(e){console.warn(key,e);}
        }
    }
    onDesk(i,...ids){this.switchTo(i);this.openApp(...ids);}
    openApp(...ids) {
        const app=ids.map(id=>Shell.AppSystem.get_default().lookup_app(id)).find(Boolean);
        if(app) app.open_new_window(-1); else Main.notify('Application unavailable',ids[0]);
    }
    uri(url){Gio.AppInfo.launch_default_for_uri_async(url,null,null,(_,r)=>{
        try{Gio.AppInfo.launch_default_for_uri_finish(r);}catch(e){Main.notify('Open failed',String(e));}
    });}
    switchTo(i){manager().get_workspace_by_index(i)?.activate(global.get_current_time());}
    paint(){
        const on='background-color: '+this.p.accent+'; color: '+this.p.bg+'; ';
        const base='border-radius: 8px; padding: 0 8px; font-weight: bold;';
        this.buttons.forEach((b,i)=>b.set_style(base+(desk().index()===i?on:'')));
        this.toggle.set_label(this.auto?'Tile':'Float');
        this.toggle.set_style(base+'color: '+this.p.accent+';');
    }
    toggleTile(){this.auto=!this.auto;this.paint();this.queue();}
    queue(){
        if(!this.auto || this.timer) return;
        this.timer=GLib.timeout_add(GLib.PRIORITY_DEFAULT,120,()=>{
            this.timer=0;
            if(this.auto) this.arrange();
            return GLib.SOURCE_REMOVE;
        });
    }
    arrange(){
        for(let i=0;i<Main.layoutManager.monitors.length;i++){
            const windows=desk().list_windows().filter(w=>normal(w)&&w.get_monitor()===i&&!this.floating.has(w))
                .sort((a,b)=>a.get_stable_sequence()-b.get_stable_sequence());
            const rects=boxes(desk().get_work_area_for_monitor(i),windows.length,this.p.gap);
            windows.forEach((w,j)=>place(w,rects[j]));
        }
    }
    floatWindow(){
        const w=focus(); if(!normal(w)) return;
        if(this.floating.delete(w)){this.queue();return;}
        this.floating.add(w);
        const a=w.get_work_area_current_monitor();
        place(w,[a.x+Math.floor(a.width*.15),a.y+Math.floor(a.height*.13),Math.floor(a.width*.7),Math.floor(a.height*.74)]);
        this.queue();
    }
    direction(key,move){
        const w=focus(); if(!normal(w))return;
        const r=w.get_frame_rect();
        const horizontal='hl'.includes(key), sign='hk'.includes(key)?-1:1;
        let best=Infinity,other=null;
        for(const v of desk().list_windows()){
            if(v===w||!normal(v))continue;
            const b=v.get_frame_rect(), dx=b.x+b.width/2-r.x-r.width/2,dy=b.y+b.height/2-r.y-r.height/2;
            const ahead=sign*(horizontal?dx:dy), cost=ahead+2*Math.abs(horizontal?dy:dx);
            if(ahead>1 && cost<best){best=cost;other=v;}
        }
        if(!move){if(other) Main.activateWindow(other);return;}
        const coords=a=>[a.x,a.y,a.width,a.height];
        if(other){place(w,coords(other.get_frame_rect()));place(other,coords(r));}
        else {
            const a=w.get_work_area_current_monitor(),g=this.p.gap;
            
            const half=horizontal?[Math.floor((a.width-3*g)/2),a.height-2*g]:[a.width-2*g,Math.floor((a.height-3*g)/2)];
            place(w,[a.x+g+(key==='l'?half[0]+g:0),a.y+g+(key==='j'?half[1]+g:0),...half]);
        }
    }
    launcher(){
        if(this.dialog) return;
        const dialog=new Modal.ModalDialog({styleClass:'last-train-launcher'});
        this.dialog=dialog;
        dialog.connect('destroy',()=>{this.dialog=null;});
        const box=dialog.contentLayout;
        box.set_style('width: 510px; background-color: '+this.p.bg+'; border-radius: 12px; padding: 15px; spacing: 4px;');
        const entry=new St.Entry({hint_text:'Apps, workspaces, files or 12 * 4',can_focus:true,
          style:'padding: 10px; margin-bottom: 8px; border-radius: 8px; color: #f2f4f8; background-color: #303543;'});
        box.add_child(entry);
        const items=labels.map((name,i)=>['Workspace '+(i+1)+'   '+name,()=>this.switchTo(i)]);
        items.push(['Toggle tiling',()=>this.toggleTile()],['Lock screen',()=>Main.screenShield.lock(true)],
            ['Power settings',()=>Gio.Subprocess.new(['gnome-control-center','power'],Gio.SubprocessFlags.NONE)],
            ['Power off…',()=>Gio.Subprocess.new(['gnome-session-quit','--power-off'],Gio.SubprocessFlags.NONE)]);
        for(const a of Shell.AppSystem.get_default().get_installed()){
            if(!a.should_show())continue;
            const app=Shell.AppSystem.get_default().lookup_app(a.get_id());
            if(app)items.push([a.get_display_name(),()=>app.activate()]);
        }
        const rows=[],recent=[];
        let results=[],selected=0;
        const choose=i=>{const item=results[i];if(!item)return;dialog.close();item[1]();};
        for(let i=0;i<7;i++){
            const row=new St.Button({x_expand:true});
            row.connect('clicked',()=>choose(i));box.add_child(row);rows.push(row);
        }
        const paint=()=>rows.forEach((r,i)=>{
            r.visible=i<results.length;
            if(!r.visible)return;
            r.set_label(results[i][0].slice(0,62));
            r.set_style('padding: 7px; border-radius: 7px; '+(i===selected?'background-color: '+this.p.accent+'; color: '+this.p.bg+';':'color: #f2f4f8;'));
        });
        const update=()=>{
            const q=entry.get_text().trim().toLowerCase();
            results=[...items,...recent].map(it=>[it,score(q,it[0])]).filter(x=>Number.isFinite(x[1]))
                .sort((a,b)=>a[1]-b[1]).slice(0,7).map(x=>x[0]);
            const answer=calculate(q);
            if(answer!==null)results.unshift(['Copy result   '+answer,()=>St.Clipboard.get_default().set_text(St.ClipboardType.CLIPBOARD,answer)]);
            if(!results.length)results.push(['No matches   ·   Open Files',()=>this.uri(Gio.File.new_for_path(GLib.get_home_dir()).get_uri())]);
            results=results.slice(0,7);selected=0;paint();
        };
        entry.clutter_text.connect('text-changed',update);
        entry.clutter_text.connect('activate',()=>choose(selected));
        entry.clutter_text.connect('key-press-event',(_,ev)=>{
            const k=ev.get_key_symbol();
            if(k===Clutter.KEY_Escape){dialog.close();return Clutter.EVENT_STOP;}
            if(k===Clutter.KEY_Down||k===Clutter.KEY_Up){
                selected=(selected+(k===Clutter.KEY_Up?-1:1)+results.length)%results.length;paint();
                return Clutter.EVENT_STOP;
            }
            return Clutter.EVENT_PROPAGATE;
        });
        dialog.setInitialKeyFocus(entry.clutter_text);update();
        if(!dialog.open()){dialog.destroy();return;}
        const scan=Gio.Subprocess.new(['/usr/bin/python3',this.dir.get_child('files.py').get_path()],Gio.SubprocessFlags.STDOUT_PIPE);
        scan.communicate_utf8_async(null,null,(proc,result)=>{
            try{
                const files=JSON.parse(proc.communicate_utf8_finish(result)[1]);
                if(this.dialog!==dialog)return;
                for(const [name,url] of files)recent.push(['File   '+name,()=>this.uri(url)]);
                if(entry.get_text() && selected===0)update();
            }catch(e){console.warn(e);}
        });
        const file=Gio.File.new_for_path(GLib.get_user_data_dir()+'/recently-used.xbel');
        file.load_contents_async(null,(f,res)=>{
            try{
                const bytes=f.load_contents_finish(res)[1];
                if(this.dialog!==dialog || bytes.length>2000000)return;
                const xml=new TextDecoder().decode(bytes);
                for(const match of Array.from(xml.matchAll(/<bookmark\s+href="(file:\/\/[^"]+)"/g)).slice(-32).reverse()){
                    const url=match[1].replaceAll('&amp;','&');
                    recent.push(['Recent   '+Gio.File.new_for_uri(url).get_basename(),()=>this.uri(url)]);
                }
                if(entry.get_text() && selected===0)update();
            }catch{ /* No recent files */ }
        });
    }
    disable(){
        if(this.timer){GLib.Source.remove(this.timer);this.timer=0;}
        this.dialog?.destroy();
        for(const [obj,id] of this.signals) obj.disconnect(id);
        for(const name of this.bindings) Main.wm.removeKeybinding(name);
        this.strip?.destroy();
        Main.panel.set_style(this.previous??'');
        this.keys=null; this.buttons=[];this.signals=[];this.bindings=[];
    }
}
'''
FILE_SEARCH=r'''# Do not index contents or write a persistent file list.
import json,os,time
from pathlib import Path
results=[]
deadline=time.monotonic()+0.35
for folder in ('Documents','Downloads','Desktop'):
    for root,dirs,files in os.walk(Path.home()/folder):
        if time.monotonic()>deadline or len(results)>=1800:break
        dirs[:]=sorted(d for d in dirs if not d.startswith('.') and d not in ('node_modules','build','target','venv'))
        for name in files:
            if len(results)>=1800:break
            if not name.startswith('.'):
                results.append([name,(Path(root)/name).as_uri()])
print(json.dumps(results))
'''
# Each logo is plain ASCII. Fastfetch interprets $1 and $2 as palette slots.
themes={
 'last-train':('last-train','#192334','#ff9182','#7998ad','orange','Yaru'),
 'carbonfox':('ferry-lights','#16181f','#82b6ff','#be95ff','blue','Yaru-blue'),
 'kanagawa':('winter-bell','#1f1f28','#e6c384','#7fb4ca','teal','Yaru-viridian')
}
signature,base,accent,secondary,gtk_accent,yaru=themes[args.identity]
art={
'last-train':r"""
$2          __==__
$1       .-'------'-.
      /  LAST TRAIN \
     | .----. .----. |
     | |   /| |   /| |
     | '----' '----' |
     |---------------|
$2     |  (o)     (o)  |
$1     '---._______ .--'
        [___|___]
$2       /  _____  \
      /__/_____|__\
     /             \
""",
'carbonfox':r"""
$2                 .  .
              . '
$1            _|=|_
          _/_____|_
         | [] [] []|
      ___|_________|__
     / [] [] [] [] [] \
$2  __/__________________\___
$1  \   o   o   o   o   o  /
   \____________________/
$2  ~ ~  ~ ~  ~ ~  ~ ~  ~ ~
    ~ ~   ~ ~   ~ ~   ~
""",
'kanagawa':r"""
$2     .         |       *
$1              /+\
          _.-'___'-._
          '--|: :|--'
         _.-'-----'-._
         '---|: :|---'
$2   *      .-'-----'-.    .
$1       --'___________'--
          | [] | [] |
       ___|____|____|___
$2   ~ ~   ~ ~   ~ ~   ~ ~
      ~ ~   ~ ~   ~ ~
"""}
def fetch_style():
    # Keep generated files outside the Git checkout, including when the
    # workstation folder is a Stow link.
    root=config/'fastfetch'
    custom=home/'.config/zain-workstation/fastfetch'
    if root.is_symlink(): preserve(root)
    if custom.parent.is_symlink() or custom.is_symlink():
        raise RuntimeError('Fastfetch destination is a directory link. Skipping to protect the checkout.')
    logo=root/'urban.txt'
    write(logo,art[args.identity].strip('\n')+'\n')
    def rgb(x): return '38;2;'+';'.join(str(c) for c in bytes.fromhex(x[1:]))
    obj={'logo':{'type':'file','source':str(logo),'color':{'1':rgb(accent),'2':rgb(secondary)},
                 'padding':{'right':3,'top':1}},
         'display':{'separator':'  ','color':{'keys':rgb(accent),'title':rgb(secondary)}},
         'modules':['title','separator','os','host','kernel','uptime','de','terminal','shell','cpu','memory',
                    {'type':'disk','folders':'/'},'break','colors']}
    json_save(root/'config.jsonc',obj)
    link(root/'config.jsonc',custom/'config.jsonc')
    if shutil.which('fastfetch'):
        run('fastfetch','--config',root/'config.jsonc',stdout=subprocess.DEVNULL)
    else:raise RuntimeError('fastfetch is missing. Configuration is saved.')
def visuals():
    packages=[]
    if not shutil.which('fastfetch'): packages.append('fastfetch')
    if not Path('/usr/share/icons/Papirus-Dark/index.theme').exists(): packages.append('papirus-icon-theme')
    if not shutil.which('glib-compile-schemas'): packages.append('libglib2.0-bin')
    if packages:
        run('sudo','apt-get','update')
        run('sudo','apt-get','install','-y',*packages)
EXT_ID='last-train@zattyt.local'
SCHEMA='org.gnome.shell.extensions.last-train'
def install_desktop():
    import xml.etree.ElementTree as ET
    root=data/'gnome-shell/extensions'/EXT_ID
    if not shutil.which('gnome-shell'): raise RuntimeError('GNOME Shell unavailable')
    version=subprocess.check_output(['gnome-shell','--version'],text=True)
    if not re.search(r'\b50\b',version):
        raise RuntimeError('The window manager extension targets GNOME Shell 50 on Ubuntu 26.04. Found '+version.strip())
    keys={'launcher':'<Super>slash','terminal':'<Super>Return','browser':'<Super>b','notes':'<Super>n',
          'files':'<Super>e','tile':'<Super>t','float':'<Super><Shift>space','full':'<Super>f'}
    for key in 'hjkl':
        keys['focus-'+key]='<Super><Alt>'+key
        keys['move-'+key]='<Super><Alt><Shift>'+key
    for i in range(1,6):
        keys['desk-'+str(i)]='<Super><Alt>'+str(i)
        keys['send-'+str(i)]='<Super><Alt><Shift>'+str(i)
    tree=ET.Element('schemalist')
    schema=ET.SubElement(tree,'schema',id=SCHEMA,path='/org/gnome/shell/extensions/last-train/')
    for key,value in keys.items():
        binding=ET.SubElement(schema,'key',name=key,type='as')
        ET.SubElement(binding,'default').text=repr([value])
    with tempfile.TemporaryDirectory() as tmp:
        filename=SCHEMA+'.gschema.xml'
        ET.ElementTree(tree).write(Path(tmp)/filename,encoding='utf-8')
        run('glib-compile-schemas','--strict',tmp)
        for f in (filename,'gschemas.compiled'):write(root/'schemas'/f,(Path(tmp)/f).read_bytes())
    write(root/'extension.js',EXT_CODE)
    frame=('#dashtodockContainer #dash .dash-background, #dashtodockContainer .dash-background { '
           'border-radius: 16px; box-shadow: 0 0 0 1px #ff9182; }\n' if args.identity=='last-train' else '')
    write(root/'stylesheet.css',frame+
        '#panel .panel-button:hover { background-color: '+secondary+'; color: '+base+'; border-radius: 8px; }\n'
        '.notification-banner { background-color: '+base+'; border-radius: 12px; border-left: 3px solid '+accent+'; }\n'
        '.last-train-launcher { background-color: '+base+'; border-radius: 16px; border: 1px solid '+secondary+'; }\n')
    write(root/'files.py',FILE_SEARCH)
    json_save(root/'identity.json',{'bg':base,'accent':accent,'gap':args.gap})
    json_save(root/'metadata.json',{'uuid':EXT_ID,'name':'Ares Desktop','description':'Workspace panel, launcher and optional window tiling','shell-version':['50'],'settings-schema':SCHEMA,'version':1})
    shell=settings('org.gnome.shell')
    if not shell:raise RuntimeError('GNOME Shell settings unavailable')
    enabled=shell.get_strv('enabled-extensions')
    disabled=shell.get_strv('disabled-extensions')
    group('org.gnome.shell',{'enabled-extensions':list(dict.fromkeys([*enabled,EXT_ID])),
                             'disabled-extensions':[e for e in disabled if e!=EXT_ID]})
    if shell.get_boolean('disable-user-extensions'):
        print('User extensions are globally disabled. Enable them in Extensions when ready.')
    print('Sign out and back in to load the desktop extension. Super+/ opens search.')
print('Ares desktop identity:',args.identity,' |  Window gap:',args.gap)
if args.identity=='last-train':
    print('Last Train: 1px coral outlines on the GNOME dock and floating Ghostty windows.')
if args.preview:
    print('Would install Fastfetch, Papirus Dark and the local GNOME 50 desktop extension.')
    print('Super+/ launcher, Super+T tiling, Super+Shift+Space float, Super+Alt+H/J/K/L focus.')
else:
    if args.desktop_only: attempt('Ghostty frame',ghostty_frame)
    attempt('Appearance packages',visuals)
    attempt('Custom Fastfetch',fetch_style)
    attempt('GNOME desktop controls',install_desktop)

def dock_favorites():
    folders=[data/'applications',home/'.local/share/flatpak/exports/share/applications',
             Path('/var/lib/flatpak/exports/share/applications'),Path('/var/lib/snapd/desktop/applications')]
    folders.extend(Path(p)/'applications' for p in os.getenv('XDG_DATA_DIRS','/usr/local/share:/usr/share').split(':') if p)
    apps=[
        ('Ghostty',['com.mitchellh.ghostty.desktop','ghostty.desktop']),
        ('Firefox',['firefox_firefox.desktop','firefox.desktop','org.mozilla.firefox.desktop','firefox-esr.desktop']),
        ('Obsidian',['md.obsidian.Obsidian.desktop','obsidian.desktop','obsidian_obsidian.desktop']),
        ('Files',['org.gnome.Nautilus.desktop']),
        ('Settings',['org.gnome.Settings.desktop','gnome-control-center.desktop'])]
    found=[]
    for label,ids in apps:
        desktop=next((i for i in ids if any((d/i).is_file() for d in folders)),None)
        if desktop: found.append(desktop)
        else: print('No current desktop entry for',label)
    if args.preview:
        print('Dock order after installation: Ghostty, Firefox, Obsidian, Files, Settings')
    elif found:
        group('org.gnome.shell',{'favorite-apps':found})

def collection():
    # GNOME reads per-user wallpaper catalogs on opening the Appearance panel.
    import xml.etree.ElementTree as ET
    catalog=ET.Element('wallpapers')
    for key,relpath in scenes.items():
        picture=data/'backgrounds'/'personal-design'/Path(relpath).name
        if not picture.is_file() or args.refresh:
            try:
                blob=artwork(relpath)
                validate_picture(blob)
                put(picture,blob)
            except Exception as exc:
                errors.append('Wallpaper '+key)
                print('Could not refresh',key,exc,file=sys.stderr)
        if not picture.is_file(): continue
        item=ET.SubElement(catalog,'wallpaper',deleted='false')
        for field,value in [('name','Ares · '+key.replace('-',' ').title()),('filename',str(picture)),
                            ('options','zoom'),('shade_type','solid'),('pcolor','#192334'),('scolor','#192334')]:
            ET.SubElement(item,field).text=value
    if len(catalog):
        output=ET.tostring(catalog,encoding='utf-8',xml_declaration=True)
        write(data/'gnome-background-properties'/'ares.xml',output)
        print('Ares wallpapers registered:',len(catalog))


if args.preview: print('Would add all five Ares wallpapers to Settings → Appearance and prefer Papirus Dark.')
else: attempt('GNOME wallpaper collection',collection)
rel=scenes[args.scene or signature]
if args.wallpaper:
    path=args.wallpaper.expanduser().resolve()
    try: validate_picture(path.read_bytes())
    except Exception as e: parser.error(str(e))
else:
    path=data/'backgrounds'/'personal-design'/Path(rel).name
    if not path.is_file() and not args.preview: path=None

fonts=families()
for family in ('Inter','STIX Two Text','GoMono Nerd Font Mono'):
    if family not in fonts:
        attempt(family,lambda:install_font(family))
        if args.preview: fonts.add(family)
if not args.preview: fonts=families()
if not any((root/bibata/'cursors/left_ptr').is_file() for root in roots):
    attempt(bibata,install_cursor)
style={'color-scheme':'prefer-dark','accent-color':gtk_accent,'cursor-size':24,'clock-show-weekday':True,'clock-show-date':True,'enable-animations':False}
for theme in (yaru+'-dark','Yaru-dark','Adwaita-dark'):
    if (Path('/usr/share/themes')/theme/'gtk-3.0/gtk.css').is_file():
        style['gtk-theme']=theme
        break
if not args.preview and not any((root/'Papirus-Dark/index.theme').is_file() for root in roots):
    print('Papirus Dark missing. Keeping an available fallback.',file=sys.stderr)
    errors.append('Papirus Dark')
for theme in ('Papirus-Dark',yaru,'Yaru'):
    if any((root/theme/'index.theme').exists() for root in roots):
        style['icon-theme']=theme
        break
for cursor in ('Bibata-Modern-Classic','macOS','Breeze_Dark'):
    if args.preview or any((root/cursor/'cursors/left_ptr').is_file() for root in roots):
        style['cursor-theme']=cursor
        break
else:
    print('Keeping current pointer theme. Preferred cursor: Bibata Modern Classic.')
for key,names,size in [
    ('font-name',('Inter','STIX Two Text'),11),
    ('document-font-name',('STIX Two Text',),12),
    ('monospace-font-name',('GoMono Nerd Font Mono','GoMono Nerd Font','Go Mono'),13)]:
    for family in names:
        if family in fonts:
            style[key]=f'{family} {size}'
            break
    else:
        print('Keeping',key,'until available:',names[0])
group(interface,style)
dock_favorites()
for device in ('mouse','touchpad'):
    direction=getattr(args,device+'_scroll')
    if direction!='keep':
        group('org.gnome.desktop.peripherals.'+device,{'natural-scroll':direction=='natural'})
group(dock,{'dock-position':'LEFT','extend-height':False,'dock-fixed':False,
            'autohide':True,'intellihide':False,'dash-max-icon-size':36,
            'show-trash':False,'show-mounts':False,'background-color':base,'custom-background-color':True,'transparency-mode':'FIXED','background-opacity':0.91,'show-apps-at-top':True})
group('org.gnome.shell.extensions.ding',{'show-home':False,'show-trash':False,
                                        'show-volumes':False,'show-network-volumes':False})
group('org.gnome.mutter',{'center-new-windows':True,'dynamic-workspaces':False,'edge-tiling':True})
group('org.gnome.desktop.wm.preferences',{'num-workspaces':5,'workspace-names':['Terminal','Browser','Notes','Workspace','Scratch'],'button-layout':'appmenu:minimize,maximize,close'})

group('org.gnome.desktop.screensaver',{'picture-uri':path.as_uri()} if path else {})
if path:
    uri=path.as_uri()
    group(background,{'picture-uri':uri,'picture-uri-dark':uri,'picture-options':'zoom',
                      'primary-color':base,'secondary-color':secondary})
else:
    print('Keeping current wallpaper.')
if args.preview:
    print('Preview only.',len(plan),'changes.')
    sys.exit(0)
if not plan:
    if errors: sys.exit('Incomplete: '+', '.join(errors))
    print('No changes needed.')
    sys.exit(0)
original=json.loads(state.read_text()) if state.exists() else {}
for name,s,key,v in plan:
    old=s.get_user_value(key)
    original.setdefault(name,{}).setdefault(key,None if old is None else old.print_(True))
save(original)
for name,s,key,v in plan:
    if not s.set_value(key,v):
        sys.exit('Could not apply '+key+'. Use --undo to restore.')
Gio.Settings.sync()
failed=[key for name,s,key,v in plan if s.get_value(key)!=v]
if failed:
    sys.exit('Could not verify: '+', '.join(failed)+'. Backup: '+str(state))
print('Applied',len(plan),'changes. Original values saved in',state)
if errors: sys.exit('Incomplete: '+', '.join(errors))
PY
