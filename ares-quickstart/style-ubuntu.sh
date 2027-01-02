#!/usr/bin/env bash
# Last Train | Ubuntu GNOME, workstation apps and local vault. Run from a terminal inside the VM.
set -eu
export ARES_STARTUP_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)/startup"
exec /usr/bin/python3 - "$@" <<'PY'
import argparse, json, os, shutil, subprocess, sys
from pathlib import Path
from gi.repository import Gio, GLib

parser = argparse.ArgumentParser(prog='style-ubuntu.sh', description='Apply your Last Train desktop style to this GNOME user. Installs workstation apps and configures your local Obsidian vault.')
mode = parser.add_mutually_exclusive_group()
mode.add_argument('--preview', action='store_true', help='Show settings without changing anything')
mode.add_argument('--undo', action='store_true', help='Restore GNOME preferences, startup themes and avatar. Apps, files, login shell and dotfile links remain.')
parser.add_argument('--wallpaper', type=Path, help='Use a local PNG or JPEG. Keep it in its current location.')
parser.add_argument('--scene',choices=['last-train','winter-bell','ferry-lights','winter-bell-wide','ferry-lights-wide'],help='Repository artwork (default: last-train)')
parser.add_argument('--refresh',action='store_true',help='Refresh all five GNOME wallpapers from the checkout or GitHub')
parser.add_argument('--identity',choices=['last-train','carbonfox','kanagawa'],default='last-train',help='Desktop preset')
parser.add_argument('--logo',choices=['marble','compact','etch','scene'],default='marble',
                    help='Fastfetch portrait or the desktop preset artwork')
parser.add_argument('--gap',type=int,default=10,help='Space in logical pixels around tiles, 0 to 48')
parser.add_argument('--skip-startup',action='store_true',help='Leave boot, login and account picture alone')
parser.add_argument('--desktop-only',action='store_true',help='Skip workstation, shell and vault provisioning when switching presets')
parser.add_argument('--shortcuts',action='store_true',help='Print the desktop shortcut list and exit')
for device in ('mouse','touchpad'):
    parser.add_argument('--'+device+'-scroll',choices=['natural','traditional','keep'],default='natural',
                        help='Scrolling direction (default: natural)')
args = parser.parse_args()
if args.shortcuts:
    print('''GNOME 50   |   Ares Desktop
Super + A                  Ares application browser (Super + Shift + A for GNOME grid)
Tab / Shift + Tab          Next / previous category while browsing
Up / Down, PgUp / PgDn     Select app or change page
Ctrl + D, Enter, Esc       Star or unstar, open, close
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

startup=Path(os.environ['ARES_STARTUP_DIR'])/'setup.sh'
if args.undo:
    if not args.skip_startup and Path('/var/lib/ares-startup/active').is_file():
        subprocess.run(['bash',startup,'undo'],check=True)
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

# Each pair of rows becomes one terminal line. Palette 0 is transparent.
portraits = {
    'compact': (
        '00000000000000000000000000000000',
        '00000000000000333200000000000000',
        '00000000000017966710444200000000',
        '00000000284079303336988820000000',
        '00000002830396279999753450000000',
        '00000008803995896112420557600000',
        '000001179667789548998259720ddb00',
        '0000182276544265998898455ccc0000',
        '00005920279996199644695110000000',
        '00003995698679396132287555200000',
        '000012318822355735986865dcbddd00',
        '000299754169725339246223cccc0000',
        '00089888999351253942124420000000',
        '00498534686125996366379210bb0000',
        '00596211111489999840580bcddcb000',
        '004960452558999986208975bba00000',
        '00079534598999741004630000000000',
        '0000326359755410dc01681210000000',
        '0000397122174000cb26dd2510000000',
        '0000770152197565557dd76300000000',
        '00003721152979999dddd84100000000',
        '00000273043989997dd9963000000000',
        '0000000002398879dd99650000000000',
        '0000000000342279d897530000000000',
        '00000000003438899997510000000000',
        '00000000002413437996400000000000',
        '00000000000445589974000000000000',
        '00000000000345689740000000000000',
        '00000000000089997400000000000000',
        '00000000000035443000000000000000',
        '00000000000000000000000000000000',
        '00000000000000000000000000000000',
    ),
    'marble': (
        '0000000000000000000000000000000000000000000000',
        '0000000000000000012212432331000000000000000000',
        '00000000000000004315544443221100bb000000000000',
        '0000000000000033646643343211122100000000000000',
        '00000000001005556662011201423332c1000000000000',
        '00000000230025526740156666555c2000000000000000',
        '00000000621456425642666445543b1b00011bb0000000',
        '0000000255677765333566663002343cbb1bbc00000000',
        '00000004134223543255212562113c5d4222bbbb010000',
        '000000014577633227520004520111000000000000000b',
        '00000025565554216510221431123111001bb000000000',
        '0000006342112321631423441024565c332ccbbb0000b0',
        '0000214221116765431212222235565c110000000000b0',
        '000051124667765423222354345431122232bbba000000',
        '0000454465553211111255211110012234cccdcbb00000',
        '0000133521342110144465bb3100000000000000000000',
        '0000046444520001466c55cc340000b00b000000000000',
        '0000363011100023666c5cc43201123211000000000000',
        '0000451011000145556ccc455201221101112cccbb0000',
        '000054212000124557ddc67640110001001232cbb00000',
        '000023331000144666dc67520000bb12010100000a0000',
        '000001021100256655c6510b00011131145cc000000000',
        '0000001431004465433100cdc002123b22221100000000',
        '0010002310003442310000bcb11214c000001000000000',
        '00010013111000003510000012cc4411b0000000000000',
        '0000110110200000375444455dc541bb0000000000000c',
        '000000100210101037555665cc43bbbb11101b000000bd',
        '000001111001101126555555c45b2ccb0000bb000000bd',
        '0010000011000102166564454543ccb0010000b10000bd',
        '100100001111110126754365553cc2201100b00122100b',
        '0110a0011111100013310466544cb34210000122100000',
        '000111111111111102203665554c343100012210000000',
        'c00000111111110101312012244c433100132001010000',
        'c00001111bbb1111112114545433332002330001110000',
        'c01bb1111111111111021001333331004312001111110b',
        '00bc1cc112222121000023665543101432210011121100',
        '00bc11b112223310000024454420004332210012210010',
        '01bc111122331000000002122100144332200121000000',
        '0001111224211000000000010001433200100110000000',
        '011111b25211100000000002001433100010010000001b',
        '000111c223211010000000011114310000100000012221',
        '001111b120311010000100002104200000bb0000211001',
        '00bb11b120031100021000003224000000b00001001122',
        '01cc11b11101210131100000422300000bcb0010122323',
        '00cc11b111001233121000114231000000b00012222321',
        '0bdd101111000223220001444541000100c00122332113',
    ),
    'etch': (
        '0000000000000000000000000000000000000000000000000000000000',
        '0000000000000000000000011000341112200000000000000000000000',
        '0000000000000000000003333555424543100000000000000000000000',
        '00000000000000000000441365543553211211000a0000000000000000',
        '0000000000000000024465566423343211212321100000000000000000',
        '0000000000001000365566763011120023233333c21000000000000000',
        '0000000000032000655267741023555555554c21000000000000000000',
        '000000000044000053316664026666666645432b0000011bbb0b000000',
        '000000000065136776425454356664234332b000000011110000000000',
        '000000000346567776653333566666510113344ccbbbbbcc0000000000',
        '0000000014135533356431255311366411043d5d44333bbbbb11100000',
        '0000000003424554214313663110046420012212110000000000000000',
        '000000000125777653222752000003631023110000010000000000000b',
        '00000000565643454311562113321442023432220002bbb00000000000',
        '000000036342111122116521431345201245665c344bcccbbbbb000bb0',
        '000000324122000367644421302331112245665c2111bb000000000bbb',
        '0000032132144357765434312122565346553222200100000000000000',
        '0000054012676666533321232235433354321112cc4c3ccddccb000000',
        '0000045555644553220121112554b100100001223443cccccb00000000',
        '0000003335211453111013354564bb2210000000000000000000000000',
        '000000156434353100112556cc64cc33300000b00b00b0000000000000',
        '000000564224421000125666cc6ccc4330101121111000100000000000',
        '000003641001100001445566dcccc54c20113c32112000000000000000',
        '000004531011000012555566ccdc555400122211000b13cddcdcb00000',
        '00000554113000011345567ddc577662b11010010002243cccc0000000',
        '00000343442100012446666dc67764100100bb0300001b000000000000',
        '0000002211110001455656cc66631000000bb132124332100000b00000',
        '0000000004211002466556c55400bcbb001111211155ccc1b000000000',
        '0100000034310003546444331000cdc000211331122221100000000000',
        '0010000033100003454232000000bcbb112134c0000001000000001000',
        '000110002310100011001430000000b02bcc5320000000000000000000',
        '00001100022111000000166311122223cdc54201b01000000000000000',
        '0000001100002100001017655555556cd4541bbc000000b000000000bd',
        '0000000110012101001016655556655c443bbbcc2011011b00000000cd',
        '0000001111100011002115656555554c45bb3ccb00100b0b0000bb00cd',
        '0000001001110000001213765544455c44b4ccc0001000011b000000cd',
        '00010010000110101102237667645454533ccb300110000001100000cd',
        '11000000011111111001247653236555533c12301100b0b0012221000b',
        '001100b001111111000013321025666544cc3432200010113210000000',
        '000110b0111111111b0102210156665554cc44320b0b01231000000b00',
        'd000000111011111110100331332232344c34331000023210000000000',
        'd000000111bbbb11101111120002445433343331000332000110100000',
        'd0000001111bbbb1111111111134334443333310014321001111110000',
        'd00bb1b1111b11b11111210021000123333321002521200011111110bb',
        'b00bb1bdb11b1221112200000213555544320002431220001111111100',
        '000cc11cb1122222231000000245565543200034332220001122211100',
        '000cc11111122b23210000000043334321000253331110011221000000',
        '001cc11111223431100000000012111100004433322210012200000000',
        '0001101112234211100000000000010000043332100110021000000000',
        '0111101122432111100000000000021000333310000100110000000000',
        '0010111cb2343111001000000000021111533100000100100000012222',
        '0001b12cb2213211011000000000012101432000000000000001222211',
        '0000111b2121131101100001100000321043000000bcc0000021110011',
        '001bb11bb2210131000001210000002221420000000bb0000110011222',
        '001cc11cb212002210002311000000231241000000bbb0001001222222',
        '010cb01111111002211421210000003313200000000bb0010122223222',
        '10bdc11b11111000214212100001134224100000000cb0001332323212',
        '0bcddb1101102000121312100012544564100012000c00022323320033',
    ),
    'header': (
        '000000000000000000',
        '000002066515520000',
        '000052475878441000',
        '000184878465373bb0',
        '00342675586763bb00',
        '002658576444864bb0',
        '00775563454522cc00',
        '048467348553720b00',
        '0562237998366ccb00',
        '016448773b05210000',
        '003622621c4d520000',
        '0034237898dd600000',
        '000203888d87200000',
        '000001359895000000',
        '000000345883000000',
        '000000357830000000',
        '000000155300000000',
        '000000000000000000',
    ),
}
def portrait(name):
    palette = '161616 353644 535365 777486 9e94a0 bcaeaf d9c6bf ebdbcf f9e9da fff4e1 802032 bd2335 f43037 ff644c'.split()
    colors = [';'.join(map(str,bytes.fromhex(c))) for c in palette]
    rows = portraits[name]
    for top,bottom in zip(rows[::2],rows[1::2]):
        line,prev = [],None
        for a,b in zip(top,bottom):
            x,y = int(a,16),int(b,16)
            if name=='etch':
                n=max(x,y)
                char=' .:-=+*#%@'[(x+y)//2] if n<10 else '#'
                fg,bg=(8 if 0<n<10 else n),0
            else:
                char,fg,bg=('▀',x,y) if x else (('▄',y,0) if y else (' ',0,0))
            if (fg,bg)!=prev:
                line.append('\033[0'+(';38;2;'+colors[fg] if fg else '')+(';48;2;'+colors[bg] if bg else '')+'m')
                prev=fg,bg
            line.append(char)
        yield ''.join(line)+'\033[0m'

if sys.stdout.isatty() and 'NO_COLOR' not in os.environ and os.getenv('TERM')!='dumb':
    for i,line in enumerate(portrait('header')):
        label={2:'A R E S',4:'Ubuntu Desktop',5:args.identity}.get(i,'')
        print(line,' ',label)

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

PHOSPHOR={"star":"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\" fill=\"currentColor\"><path d=\"M239.18,97.26A16.38,16.38,0,0,0,224.92,86l-59-4.76L143.14,26.15a16.36,16.36,0,0,0-30.27,0L90.11,81.23,31.08,86a16.46,16.46,0,0,0-9.37,28.86l45,38.83L53,211.75a16.38,16.38,0,0,0,24.5,17.82L128,198.49l50.53,31.08A16.4,16.4,0,0,0,203,211.75l-13.76-58.07,45-38.83A16.43,16.43,0,0,0,239.18,97.26Zm-15.34,5.47-48.7,42a8,8,0,0,0-2.56,7.91l14.88,62.8a.37.37,0,0,1-.17.48c-.18.14-.23.11-.38,0l-54.72-33.65a8,8,0,0,0-8.38,0L69.09,215.94c-.15.09-.19.12-.38,0a.37.37,0,0,1-.17-.48l14.88-62.8a8,8,0,0,0-2.56-7.91l-48.7-42c-.12-.1-.23-.19-.13-.5s.18-.27.33-.29l63.92-5.16A8,8,0,0,0,103,91.86l24.62-59.61c.08-.17.11-.25.35-.25s.27.08.35.25L153,91.86a8,8,0,0,0,6.75,4.92l63.92,5.16c.15,0,.24,0,.33.29S224,102.63,223.84,102.73Z\"/></svg>","code":"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\" fill=\"currentColor\"><path d=\"M69.12,94.15,28.5,128l40.62,33.85a8,8,0,1,1-10.24,12.29l-48-40a8,8,0,0,1,0-12.29l48-40a8,8,0,0,1,10.24,12.3Zm176,27.7-48-40a8,8,0,1,0-10.24,12.3L227.5,128l-40.62,33.85a8,8,0,1,0,10.24,12.29l48-40a8,8,0,0,0,0-12.29ZM162.73,32.48a8,8,0,0,0-10.25,4.79l-64,176a8,8,0,0,0,4.79,10.26A8.14,8.14,0,0,0,96,224a8,8,0,0,0,7.52-5.27l64-176A8,8,0,0,0,162.73,32.48Z\"/></svg>","terminal-window":"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\" fill=\"currentColor\"><path d=\"M128,128a8,8,0,0,1-3,6.25l-40,32a8,8,0,1,1-10-12.5L107.19,128,75,102.25a8,8,0,1,1,10-12.5l40,32A8,8,0,0,1,128,128Zm48,24H136a8,8,0,0,0,0,16h40a8,8,0,0,0,0-16Zm56-96V200a16,16,0,0,1-16,16H40a16,16,0,0,1-16-16V56A16,16,0,0,1,40,40H216A16,16,0,0,1,232,56ZM216,200V56H40V200H216Z\"/></svg>","clock-counter-clockwise":"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\" fill=\"currentColor\"><path d=\"M136,80v43.47l36.12,21.67a8,8,0,0,1-8.24,13.72l-40-24A8,8,0,0,1,120,128V80a8,8,0,0,1,16,0Zm-8-48A95.44,95.44,0,0,0,60.08,60.15C52.81,67.51,46.35,74.59,40,82V64a8,8,0,0,0-16,0v40a8,8,0,0,0,8,8H72a8,8,0,0,0,0-16H49c7.15-8.42,14.27-16.35,22.39-24.57a80,80,0,1,1,1.66,114.75,8,8,0,1,0-11,11.64A96,96,0,1,0,128,32Z\"/></svg>","globe":"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\" fill=\"currentColor\"><path d=\"M128,24h0A104,104,0,1,0,232,128,104.12,104.12,0,0,0,128,24Zm88,104a87.61,87.61,0,0,1-3.33,24H174.16a157.44,157.44,0,0,0,0-48h38.51A87.61,87.61,0,0,1,216,128ZM102,168H154a115.11,115.11,0,0,1-26,45A115.27,115.27,0,0,1,102,168Zm-3.9-16a140.84,140.84,0,0,1,0-48h59.88a140.84,140.84,0,0,1,0,48ZM40,128a87.61,87.61,0,0,1,3.33-24H81.84a157.44,157.44,0,0,0,0,48H43.33A87.61,87.61,0,0,1,40,128ZM154,88H102a115.11,115.11,0,0,1,26-45A115.27,115.27,0,0,1,154,88Zm52.33,0H170.71a135.28,135.28,0,0,0-22.3-45.6A88.29,88.29,0,0,1,206.37,88ZM107.59,42.4A135.28,135.28,0,0,0,85.29,88H49.63A88.29,88.29,0,0,1,107.59,42.4ZM49.63,168H85.29a135.28,135.28,0,0,0,22.3,45.6A88.29,88.29,0,0,1,49.63,168Zm98.78,45.6a135.28,135.28,0,0,0,22.3-45.6h35.66A88.29,88.29,0,0,1,148.41,213.6Z\"/></svg>","folder":"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\" fill=\"currentColor\"><path d=\"M216,72H131.31L104,44.69A15.86,15.86,0,0,0,92.69,40H40A16,16,0,0,0,24,56V200.62A15.4,15.4,0,0,0,39.38,216H216.89A15.13,15.13,0,0,0,232,200.89V88A16,16,0,0,0,216,72ZM40,56H92.69l16,16H40ZM216,200H40V88H216Z\"/></svg>","stack":"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\" fill=\"currentColor\"><path d=\"M230.91,172A8,8,0,0,1,228,182.91l-96,56a8,8,0,0,1-8.06,0l-96-56A8,8,0,0,1,36,169.09l92,53.65,92-53.65A8,8,0,0,1,230.91,172ZM220,121.09l-92,53.65L36,121.09A8,8,0,0,0,28,134.91l96,56a8,8,0,0,0,8.06,0l96-56A8,8,0,1,0,220,121.09ZM24,80a8,8,0,0,1,4-6.91l96-56a8,8,0,0,1,8.06,0l96,56a8,8,0,0,1,0,13.82l-96,56a8,8,0,0,1-8.06,0l-96-56A8,8,0,0,1,24,80Zm23.88,0L128,126.74,208.12,80,128,33.26Z\"/></svg>","note-pencil":"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\" fill=\"currentColor\"><path d=\"M229.66,58.34l-32-32a8,8,0,0,0-11.32,0l-96,96A8,8,0,0,0,88,128v32a8,8,0,0,0,8,8h32a8,8,0,0,0,5.66-2.34l96-96A8,8,0,0,0,229.66,58.34ZM124.69,152H104V131.31l64-64L188.69,88ZM200,76.69,179.31,56,192,43.31,212.69,64ZM224,128v80a16,16,0,0,1-16,16H48a16,16,0,0,1-16-16V48A16,16,0,0,1,48,32h80a8,8,0,0,1,0,16H48V208H208V128a8,8,0,0,1,16,0Z\"/></svg>","train":"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\" fill=\"currentColor\"><path d=\"M184,24H72A32,32,0,0,0,40,56V184a32,32,0,0,0,32,32h8L65.6,235.2a8,8,0,1,0,12.8,9.6L100,216h56l21.6,28.8a8,8,0,1,0,12.8-9.6L176,216h8a32,32,0,0,0,32-32V56A32,32,0,0,0,184,24ZM56,120V80h64v40Zm80-40h64v40H136ZM72,40H184a16,16,0,0,1,16,16v8H56V56A16,16,0,0,1,72,40ZM184,200H72a16,16,0,0,1-16-16V136H200v48A16,16,0,0,1,184,200ZM96,172a12,12,0,1,1-12-12A12,12,0,0,1,96,172Zm88,0a12,12,0,1,1-12-12A12,12,0,0,1,184,172Z\"/></svg>","squares-four":"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\" fill=\"currentColor\"><path d=\"M104,40H56A16,16,0,0,0,40,56v48a16,16,0,0,0,16,16h48a16,16,0,0,0,16-16V56A16,16,0,0,0,104,40Zm0,64H56V56h48v48Zm96-64H152a16,16,0,0,0-16,16v48a16,16,0,0,0,16,16h48a16,16,0,0,0,16-16V56A16,16,0,0,0,200,40Zm0,64H152V56h48v48Zm-96,32H56a16,16,0,0,0-16,16v48a16,16,0,0,0,16,16h48a16,16,0,0,0,16-16V152A16,16,0,0,0,104,136Zm0,64H56V152h48v48Zm96-64H152a16,16,0,0,0-16,16v48a16,16,0,0,0,16,16h48a16,16,0,0,0,16-16V152A16,16,0,0,0,200,136Zm0,64H152V152h48v48Z\"/></svg>","wrench":"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\" fill=\"currentColor\"><path d=\"M226.76,69a8,8,0,0,0-12.84-2.88l-40.3,37.19-17.23-3.7-3.7-17.23,37.19-40.3A8,8,0,0,0,187,29.24,72,72,0,0,0,88,96,72.34,72.34,0,0,0,94,124.94L33.79,177c-.15.12-.29.26-.43.39a32,32,0,0,0,45.26,45.26c.13-.13.27-.28.39-.42L131.06,162A72,72,0,0,0,232,96,71.56,71.56,0,0,0,226.76,69ZM160,152a56.14,56.14,0,0,1-27.07-7,8,8,0,0,0-9.92,1.77L67.11,211.51a16,16,0,0,1-22.62-22.62L109.18,133a8,8,0,0,0,1.77-9.93,56,56,0,0,1,58.36-82.31l-31.2,33.81a8,8,0,0,0-1.94,7.1L141.83,108a8,8,0,0,0,6.14,6.14l26.35,5.66a8,8,0,0,0,7.1-1.94l33.81-31.2A56.06,56.06,0,0,1,160,152Z\"/></svg>","gear":"<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 256 256\" fill=\"currentColor\"><path d=\"M128,80a48,48,0,1,0,48,48A48.05,48.05,0,0,0,128,80Zm0,80a32,32,0,1,1,32-32A32,32,0,0,1,128,160Zm88-29.84q.06-2.16,0-4.32l14.92-18.64a8,8,0,0,0,1.48-7.06,107.21,107.21,0,0,0-10.88-26.25,8,8,0,0,0-6-3.93l-23.72-2.64q-1.48-1.56-3-3L186,40.54a8,8,0,0,0-3.94-6,107.71,107.71,0,0,0-26.25-10.87,8,8,0,0,0-7.06,1.49L130.16,40Q128,40,125.84,40L107.2,25.11a8,8,0,0,0-7.06-1.48A107.6,107.6,0,0,0,73.89,34.51a8,8,0,0,0-3.93,6L67.32,64.27q-1.56,1.49-3,3L40.54,70a8,8,0,0,0-6,3.94,107.71,107.71,0,0,0-10.87,26.25,8,8,0,0,0,1.49,7.06L40,125.84Q40,128,40,130.16L25.11,148.8a8,8,0,0,0-1.48,7.06,107.21,107.21,0,0,0,10.88,26.25,8,8,0,0,0,6,3.93l23.72,2.64q1.49,1.56,3,3L70,215.46a8,8,0,0,0,3.94,6,107.71,107.71,0,0,0,26.25,10.87,8,8,0,0,0,7.06-1.49L125.84,216q2.16.06,4.32,0l18.64,14.92a8,8,0,0,0,7.06,1.48,107.21,107.21,0,0,0,26.25-10.88,8,8,0,0,0,3.93-6l2.64-23.72q1.56-1.48,3-3L215.46,186a8,8,0,0,0,6-3.94,107.71,107.71,0,0,0,10.87-26.25,8,8,0,0,0-1.49-7.06Zm-16.1-6.5a73.93,73.93,0,0,1,0,8.68,8,8,0,0,0,1.74,5.48l14.19,17.73a91.57,91.57,0,0,1-6.23,15L187,173.11a8,8,0,0,0-5.1,2.64,74.11,74.11,0,0,1-6.14,6.14,8,8,0,0,0-2.64,5.1l-2.51,22.58a91.32,91.32,0,0,1-15,6.23l-17.74-14.19a8,8,0,0,0-5-1.75h-.48a73.93,73.93,0,0,1-8.68,0,8,8,0,0,0-5.48,1.74L100.45,215.8a91.57,91.57,0,0,1-15-6.23L82.89,187a8,8,0,0,0-2.64-5.1,74.11,74.11,0,0,1-6.14-6.14,8,8,0,0,0-5.1-2.64L46.43,170.6a91.32,91.32,0,0,1-6.23-15l14.19-17.74a8,8,0,0,0,1.74-5.48,73.93,73.93,0,0,1,0-8.68,8,8,0,0,0-1.74-5.48L40.2,100.45a91.57,91.57,0,0,1,6.23-15L69,82.89a8,8,0,0,0,5.1-2.64,74.11,74.11,0,0,1,6.14-6.14A8,8,0,0,0,82.89,69L85.4,46.43a91.32,91.32,0,0,1,15-6.23l17.74,14.19a8,8,0,0,0,5.48,1.74,73.93,73.93,0,0,1,8.68,0,8,8,0,0,0,5.48-1.74L155.55,40.2a91.57,91.57,0,0,1,15,6.23L173.11,69a8,8,0,0,0,2.64,5.1,74.11,74.11,0,0,1,6.14,6.14,8,8,0,0,0,5.1,2.64l22.58,2.51a91.32,91.32,0,0,1,6.23,15l-14.19,17.74A8,8,0,0,0,199.87,123.66Z\"/></svg>"}
PHOSPHOR_LICENSE="MIT License\n\nCopyright (c) 2023 Phosphor Icons\n\nPermission is hereby granted, free of charge, to any person obtaining a copy\nof this software and associated documentation files (the \"Software\"), to deal\nin the Software without restriction, including without limitation the rights\nto use, copy, modify, merge, publish, distribute, sublicense, and/or sell\ncopies of the Software, and to permit persons to whom the Software is\nfurnished to do so, subject to the following conditions:\n\nThe above copyright notice and this permission notice shall be included in all\ncopies or substantial portions of the Software.\n\nTHE SOFTWARE IS PROVIDED \"AS IS\", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR\nIMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,\nFITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE\nAUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER\nLIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,\nOUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE\nSOFTWARE.\n"

MENU_JS=r'''import Clutter from 'gi://Clutter';
import GLib from 'gi://GLib';
import Gio from 'gi://Gio';
import Shell from 'gi://Shell';
import St from 'gi://St';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as PanelMenu from 'resource:///org/gnome/shell/ui/panelMenu.js';

const sections = [
    ['Favorites','star'], ['Recent','clock-counter-clockwise'],
    ['Terminal','terminal-window'], ['Development','code'], ['Notes','note-pencil'],
    ['Internet','globe'], ['Infrastructure','stack'], ['Files','folder'],
    ['System','gear'], ['Utilities','wrench'], ['All apps','squares-four'],
];
function classify(id, categories, cli) {
    const tags=new Set(categories.split(';'));
    const has=(...keys)=>keys.some(k=>tags.has(k));
    if (has('TerminalEmulator') || /ghostty|ptyxis|alacritty|wezterm/i.test(id)) return 'Terminal';
    if (has('FileManager','FileTools','Archiving','Filesystem') || /nautilus|file-roller/i.test(id)) return 'Files';
    if ((has('WordProcessor','TextEditor','Office','Documentation') && !has('Development')) ||
        /obsidian|joplin|logseq|zettlr/i.test(id)) return 'Notes';
    if (has('Virtualization','RemoteAccess') || /virt-manager|podman|docker|kubernetes|gnome.boxes|virtualbox/i.test(id)) return 'Infrastructure';
    if (has('Development','IDE','Debugger','RevisionControl','Database') ||
        /neovim|nvim|git-cola|code-oss|visualstudiocode|dbeaver|meld/i.test(id)) return 'Development';
    if (has('Network','WebBrowser','Email','Chat','InstantMessaging')) return 'Internet';
    if (has('Settings','System','Monitor','HardwareSettings')) return 'System';
    return cli ? 'Terminal' : 'Utilities';
}
function rank(query,text) {
    let total=0;
    for(const word of query.toLowerCase().trim().split(/\s+/)){
        const pos=text.indexOf(word);
        if(pos>=0){ total+=pos; continue; }
        let i=-1;
        for(const letter of word){
            i=text.indexOf(letter,i+1);
            if(i<0)return Infinity;
        }
        total+=100+i;
    }
    return total;
}
function catalog() {
    const system=Shell.AppSystem.get_default();
    const result=new Map();
    for(const info of system.get_installed()){
        const id=info.get_id();
        if(!id || !info.should_show() || result.has(id))continue;
        const app=system.lookup_app(id);
        if(!app) continue;
        const name=info.get_display_name()||info.get_name();
        const cli=info.get_boolean?.('Terminal')??false;
        const category=classify(id,info.get_categories?.()??'',cli);
        const description=info.get_description()||info.get_generic_name?.()||category;
        const text=[name,category,description,id,...(info.get_keywords?.()??[])].join(' ').toLowerCase();
        result.set(id,{id,name,cli,app,category,description,text});
    }
    return [...result.values()].sort((a,b)=>a.name.localeCompare(b.name));
}
function buckets(apps,stars,recent) {
    const groups=new Map(sections.map(([k])=>[k,[]]));
    const ids=new Map(apps.map(a=>[a.id,a]));
    for(const a of apps){
        groups.get(a.category).push(a);
        if(a.cli && a.category!=='Terminal')groups.get('Terminal').push(a);
    }
    groups.set('All apps',apps);
    groups.set('Favorites',stars.map(id=>ids.get(id)).filter(Boolean));
    groups.set('Recent',recent.map(id=>ids.get(id)).filter(Boolean));
    return groups;
}
function matching(groups,category,q,filter) {
    const query=q.trim();
    let list=groups.get(query?'All apps':category);
    if(filter!=='All')list=list.filter(a=>a.cli===(filter==='CLI'));
    if(!query)return list;
    return list.map(a=>[a,rank(query,a.text)]).filter(([,n])=>Number.isFinite(n))
        .sort((a,b)=>a[1]-b[1]).map(([a])=>a);
}
const middle=Clutter.ActorAlign.CENTER;
const label=(text,style_class='',extra={})=>new St.Label({text,style_class,y_align:middle,...extra});
const stack=(vertical=false,options={})=>new St.BoxLayout({
    orientation:vertical?Clutter.Orientation.VERTICAL:Clutter.Orientation.HORIZONTAL,...options});
function button(child,name,fn,cls='ares-hit') {
    const b=new St.Button({child,style_class:cls,accessible_name:name,can_focus:false,x_expand:true});
    b.connect('clicked',fn);
    return b;
}
const push=(box,...actors)=>actors.forEach(a=>box.add_child(a));
export class AresBrowser {
    constructor(extension) {
        this.ext=extension;
        this.settings=extension.keys;
        this.panel=new PanelMenu.Button(0,'Ares applications');
        const logo=stack(false,{style:'spacing: 6px;'});
        push(logo,this.icon('train',18),label('Ares'));
        this.panel.add_child(logo);
        this.popup=this.panel.menu;
        this.popup.actor.add_style_class_name('ares-popup');
        this.root=stack(true,{style_class:'ares-body'});
        this.popup.box.add_child(this.root);
        this.search=new St.Entry({hint_text:'Search applications…',can_focus:true,
            style_class:'ares-search',x_expand:true});
        this.search.set_primary_icon(new St.Icon({icon_name:'system-search-symbolic',icon_size:17}));
        this.sidebar=stack(true,{style_class:'ares-sidebar'});
        this.main=stack(true,{style_class:'ares-main',x_expand:true});
        const panes=stack();
        push(panes,this.sidebar,this.main);
        this.foot=label('Tab  group    ↑ ↓  select    Enter  open    Ctrl+D  star    Esc  close','ares-keys');
        push(this.root,this.search,panes,this.foot);
        this.buttons=sections.map(([name,icon],index)=>{
            const row=stack(false,{style:'spacing: 7px;'});
            const count=label('','ares-count');
            push(row,this.icon(icon),label(name,'',{x_expand:true}),count);
            const b=button(row,name,()=>this.pick(index),'ares-section');
            this.sidebar.add_child(b);
            return {b,count};
        });
        const header=stack(false,{style_class:'ares-header'});
        this.title=label('','ares-title',{x_expand:true});
        this.filterLabel=label('Type ▸');
        this.filterButton=button(this.filterLabel,'Toggle application type filters',()=>{
            this.filters.visible=!this.filters.visible;this.reset();this.focus();
        });
        this.filterButton.x_expand=false;
        this.clear=button(label('Clear'),'Clear recent list',()=>{
            this.settings.set_strv('menu-recent',[]);this.refresh();this.focus();
        });
        this.clear.x_expand=false;
        push(header,this.title,this.clear,this.filterButton);
        this.filters=stack(false,{style:'spacing: 5px;',visible:false});
        this.types=['All','GUI','CLI'].map(type=>{
            const b=button(label(type),type,()=>{this.filter=type;this.reset();this.focus();});
            this.filters.add_child(b);return b;
        });
        this.rows=stack(true,{x_expand:true,y_expand:true});
        const pager=stack(false,{style:'spacing: 8px;'});
        this.range=label('','ares-count',{x_expand:true});
        this.prev=button(label('‹'),'Previous page',()=>this.move(-this.capacity));
        this.next=button(label('›'),'Next page',()=>this.move(this.capacity));
        this.prev.x_expand=this.next.x_expand=false;
        push(pager,this.range,this.prev,this.next);
        push(this.main,header,this.filters,this.rows,pager);
        this.search.clutter_text.connect('text-changed',()=>{if(this.groups)this.reset();});
        this.popup.actor.connect('captured-event',(_,event)=>this.key(event));
        this.root.reactive=true;
        this.root.connect('scroll-event',(_,ev)=>{
            const d=ev.get_scroll_direction();
            let dy=d===Clutter.ScrollDirection.DOWN?1:d===Clutter.ScrollDirection.UP?-1:0;
            if(d===Clutter.ScrollDirection.SMOOTH)dy=ev.get_scroll_delta()[1];
            this.scroll+=dy;
            if(Math.abs(this.scroll)>=1){this.move(Math.sign(this.scroll));this.scroll=0;}
            return Clutter.EVENT_STOP;
        });
        this.popup.connect('open-state-changed',(_,open)=>{
            if(this.idle){GLib.Source.remove(this.idle);this.idle=0;}
            this.groups=null;
            if(!open)return;
            this.index=undefined;this.apps=catalog();
            this.scroll=0;
            this.filters.visible=false;
            this.search.set_text('');
            const area=Main.layoutManager.getWorkAreaForMonitor(Main.layoutManager.primaryIndex);
            const scale=St.ThemeContext.get_for_stage(global.stage).scale_factor;
            this.foot.visible=area.width/scale>=650 && area.height/scale>=620;
            this.capacity=Math.max(3,Math.min(7,Math.floor((area.height/scale-258)/59)));
            this.root.set_style('width: '+Math.min(685,Math.max(480,Math.floor(area.width/scale)-90))+'px;');
            this.refresh();
            this.pick(this.groups.get('Favorites').length?0:sections.length-1);
            this.idle=GLib.idle_add(GLib.PRIORITY_DEFAULT_IDLE,()=>{
                this.idle=0;if(this.popup.isOpen)this.focus();return GLib.SOURCE_REMOVE;
            });
        });
        Main.panel.addToStatusArea('ares-applications',this.panel,0,'left');
    }
    icon(name,size=16) {
        const file=this.ext.dir.get_child('phosphor').get_child(name+'-symbolic.svg');
        return new St.Icon({gicon:new Gio.FileIcon({file}),icon_size:size,y_align:middle});
    }
    toggle(){this.popup.toggle();}
    focus(){this.search.clutter_text.grab_key_focus();}
    refresh(){
        this.stars=this.settings.get_user_value('menu-stars')===null?
            new Gio.Settings({schema_id:'org.gnome.shell'}).get_strv('favorite-apps'):
            this.settings.get_strv('menu-stars');
        this.groups=buckets(this.apps,this.stars,this.settings.get_strv('menu-recent'));
        this.buttons.forEach(({count},i)=>count.set_text(String(this.groups.get(sections[i][0]).length)));
        if(this.index!==undefined)this.reset();
    }
    pick(i){
        this.index=(i+sections.length)%sections.length;
        this.filter='All';this.search.set_text('');this.reset();this.focus();
    }
    reset(){
        const q=this.search.get_text();
        const name=sections[this.index][0];
        this.buttons.forEach(({b},i)=>b.set_style(!q.trim()&&i===this.index?
            'background-color: #334665; border-left: 3px solid '+this.ext.p.accent+';':''));
        this.title.set_text(q.trim()?'Results':name);
        this.filterLabel.set_text((this.filter==='All'?'Type':this.filter)+(this.filters.visible?' ▾':' ▸'));
        this.clear.visible=name==='Recent'&&!q.trim();
        this.types.forEach((b,i)=>b.set_style(['All','GUI','CLI'][i]===this.filter?'background-color: #334665;':''));
        this.results=matching(this.groups,name,q,this.filter);
        this.cursor=0;
        this.render();
    }
    move(n){
        this.cursor=Math.max(0,Math.min(this.results.length-1,this.cursor+n));
        this.render();this.focus();
    }
    star(app){
        if(!app)return;
        const prev=this.cursor;
        this.settings.set_strv('menu-stars',this.stars.includes(app.id)?
            this.stars.filter(id=>id!==app.id):[...this.stars,app.id]);
        this.refresh();this.move(prev);
    }
    launch(app){
        if(!app)return;
        this.popup.close();
        try{
            app.app.activate();
            const recent=this.settings.get_strv('menu-recent').filter(id=>id!==app.id);
            this.settings.set_strv('menu-recent',[app.id,...recent].slice(0,12));
        }catch(e){Main.notify('Could not open '+app.name,String(e));}
    }
    render(){
        this.rows.destroy_all_children();
        const n=this.results.length;
        const offset=Math.floor(this.cursor/this.capacity)*this.capacity;
        this.range.set_text(n?(offset+1)+'–'+Math.min(n,offset+this.capacity)+' of '+n:'0 apps');
        this.prev.reactive=offset>0;
        this.next.reactive=offset+this.capacity<n;
        if(!n)this.rows.add_child(label(this.search.get_text()?'No matching applications':
            this.index===0?'Star an app in All apps to pin it here.':this.index===1?'Open an app from Ares to start this list.':'No apps in this group.','ares-description'));
        this.results.slice(offset,offset+this.capacity).forEach((app,i)=>{
            const row=stack(false,{style_class:'ares-app'});
            if(i+offset===this.cursor)row.add_style_pseudo_class('selected');
            const detail=stack(true,{x_expand:true,y_align:middle});
            push(detail,label(app.name,'ares-name'),label(app.description,'ares-description'));
            const line=stack(false,{style:'spacing: 10px;'});
            push(line,app.app.create_icon_texture(30),detail,label(app.cli?'CLI':'GUI','ares-count'));
            const open=button(line,app.name,()=>this.launch(app),'ares-open');
            const pinned=this.stars.includes(app.id);
            const star=button(pinned?label('★','ares-star'):this.icon('star',18),
                (pinned?'Unpin ':'Pin ')+app.name,()=>this.star(app));
            star.x_expand=false;
            push(row,open,star);this.rows.add_child(row);
        });
    }
    key(ev){
        if(ev.type()!==Clutter.EventType.KEY_PRESS)return Clutter.EVENT_PROPAGATE;
        const k=ev.get_key_symbol(), state=ev.get_state();
        if(k===Clutter.KEY_Escape)this.popup.close();
        else if(k===Clutter.KEY_Tab||k===Clutter.KEY_ISO_Left_Tab)this.pick(this.index+(state&Clutter.ModifierType.SHIFT_MASK?-1:1));
        else if(k===Clutter.KEY_Down||k===Clutter.KEY_Up)this.move(k===Clutter.KEY_Down?1:-1);
        else if(k===Clutter.KEY_Page_Up||k===Clutter.KEY_Page_Down)this.move(k===Clutter.KEY_Page_Up?-this.capacity:this.capacity);
        else if(k===Clutter.KEY_Return||k===Clutter.KEY_KP_Enter)this.launch(this.results[this.cursor]);
        else if(k===Clutter.KEY_g&&(state&Clutter.ModifierType.CONTROL_MASK)){
            this.filter={All:'GUI',GUI:'CLI',CLI:'All'}[this.filter];this.reset();
        }
        else if(k===Clutter.KEY_d&&(state&Clutter.ModifierType.CONTROL_MASK))this.star(this.results[this.cursor]);
        else return Clutter.EVENT_PROPAGATE;
        return Clutter.EVENT_STOP;
    }
    destroy(){
        if(this.idle){GLib.Source.remove(this.idle);this.idle=0;}
        this.panel.destroy();
    }
}
'''
MENU_CSS=r'''.ares-popup .popup-menu-content { background-color: @BG@; padding: 0; border-radius: 14px; }
.ares-body { color: #f2f4f8; background-color: @BG@; border: 1px solid @ACCENT@; border-radius: 14px; padding: 14px; spacing: 10px; font-family: Inter; font-size: 14px; }
.ares-search { background-color: #ffffff0e; border: 1px solid #7998ad; color: #f2f4f8; padding: 8px 12px; border-radius: 8px; }
.ares-search:focus { border-color: @ACCENT@; }
.ares-sidebar { width: 184px; padding-right: 10px; border-right: 1px solid #7998ad55; spacing: 2px; }
.ares-main { padding-left: 12px; spacing: 4px; }
.ares-hit, .ares-section { border-radius: 7px; padding: 5px 8px; color: #d4dfec; }
.ares-section { border-left: 3px solid transparent; min-height: 22px; }
.ares-section:hover, .ares-hit:hover, .ares-app:hover { background-color: #7998ad38; color: white; }
.ares-title { font-family: "STIX Two Text"; font-style: italic; font-size: 23px; }
.ares-header { spacing: 6px; }
.ares-app { padding: 0 3px; border-radius: 8px; }
.ares-app:selected { background-color: #334665; }
.ares-open { padding: 7px; }
.ares-star { color: @ACCENT@; font-size: 18px; }
.ares-name { font-weight: bold; }
.ares-description { font-size: 12px; color: #c2cedd; }
.ares-count, .ares-keys { font-family: "GoMono Nerd Font Mono", monospace; color: #b6c8d8; font-size: 12px; }
.ares-keys { border-top: 1px solid #7998ad55; padding-top: 9px; }
'''
EXT_CODE=r'''import {AresBrowser} from './applications.js';
import Clutter from 'gi://Clutter';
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
        this.browser=new AresBrowser(this);
        labels.forEach((label,i)=>this.buttons.push(add(String(i+1),label,()=>this.switchTo(i))));
        this.toggle=add('Float','Toggle automatic tiling',()=>this.toggleTile());
        const observe=(obj,name,cb)=>this.signals.push([obj,obj.connect(name,cb)]);
        observe(manager(),'active-workspace-changed',()=>{this.paint();this.queue();});
        for (const event of ['map','destroy','minimize','unminimize'])
            observe(global.window_manager,event,()=>this.queue());
        observe(Main.layoutManager,'monitors-changed',()=>this.queue());
        this.paint();
        const actions={
            'ares-browse':()=>this.browser.toggle(),launcher:()=>this.launcher(),tile:()=>this.toggleTile(),float:()=>this.floatWindow(),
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
        this.browser?.destroy();this.browser=null;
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
    if args.logo=='scene':
        write(logo,art[args.identity].strip('\n')+'\n')
    else:
        logo=root/'ares.txt'
        write(logo,'\n'.join(portrait(args.logo))+'\n')
    def rgb(x): return '38;2;'+';'.join(str(c) for c in bytes.fromhex(x[1:]))
    obj={'logo':{'type':'file','source':str(logo),'color':{'1':rgb(accent),'2':rgb(secondary)},
                 'padding':{'right':3,'top':1}},
         'display':{'separator':'  ','color':{'keys':rgb(accent),'title':rgb(secondary)}},
         'modules':['title','separator','os','host','kernel','uptime','de','terminal','shell','cpu','memory',
                    {'type':'disk','folders':'/'},'break','colors']}
    if args.logo!='scene': obj['logo']['type']='file-raw'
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
    keys={'ares-browse':'<Super>a','launcher':'<Super>slash','terminal':'<Super>Return','browser':'<Super>b','notes':'<Super>n',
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
    for name in ('menu-stars','menu-recent'):
        pref=ET.SubElement(schema,'key',name=name,type='as')
        ET.SubElement(pref,'default').text='[]'
    with tempfile.TemporaryDirectory() as tmp:
        filename=SCHEMA+'.gschema.xml'
        ET.ElementTree(tree).write(Path(tmp)/filename,encoding='utf-8')
        run('glib-compile-schemas','--strict',tmp)
        for f in (filename,'gschemas.compiled'):write(root/'schemas'/f,(Path(tmp)/f).read_bytes())
    write(root/'extension.js',EXT_CODE)
    write(root/'applications.js',MENU_JS)
    for name,svg in PHOSPHOR.items():
        write(root/'phosphor'/(name+'-symbolic.svg'),svg)
    write(root/'phosphor'/'LICENSE',PHOSPHOR_LICENSE)
    frame=('#dashtodockContainer #dash .dash-background, #dashtodockContainer .dash-background { '
           'border-radius: 16px; box-shadow: 0 0 0 1px #ff9182; }\n' if args.identity=='last-train' else '')
    write(root/'stylesheet.css',MENU_CSS.replace('@BG@',base).replace('@ACCENT@',accent)+frame+
        '#panel .panel-button:hover { background-color: '+secondary+'; color: '+base+'; border-radius: 8px; }\n'
        '.notification-banner { background-color: '+base+'; border-radius: 12px; border-left: 3px solid '+accent+'; }\n'
        '.last-train-launcher { background-color: '+base+'; border-radius: 16px; border: 1px solid '+secondary+'; }\n')
    write(root/'files.py',FILE_SEARCH)
    json_save(root/'identity.json',{'bg':base,'accent':accent,'gap':args.gap})
    json_save(root/'metadata.json',{'uuid':EXT_ID,'name':'Ares Desktop','description':'Workspace panel, launcher and optional window tiling','shell-version':['50'],'settings-schema':SCHEMA,'version':2})
    shell=settings('org.gnome.shell')
    if not shell:raise RuntimeError('GNOME Shell settings unavailable')
    # Keep the stock grid available without competing for Super+A.
    native=settings('org.gnome.shell.keybindings')
    if native and native.props.settings_schema.has_key('toggle-application-view'):
        old=native.get_strv('toggle-application-view')
        updated=[k for k in old if k.lower()!='<super>a']
        if len(updated)!=len(old):
            if not updated: updated=['<Super><Shift>a']
            group('org.gnome.shell.keybindings',{'toggle-application-view':updated})
    enabled=shell.get_strv('enabled-extensions')
    disabled=shell.get_strv('disabled-extensions')
    group('org.gnome.shell',{'enabled-extensions':list(dict.fromkeys([*enabled,EXT_ID])),
                             'disabled-extensions':[e for e in disabled if e!=EXT_ID]})
    if shell.get_boolean('disable-user-extensions'):
        print('User extensions are globally disabled. Enable them in Extensions when ready.')
    print('Sign out and back in to load the desktop extension. Super+A browses applications. Super+/ opens search.')
print('Ares desktop identity:',args.identity,' |  Fastfetch:',args.logo,' |  Window gap:',args.gap)
if args.identity=='last-train':
    print('Last Train: 1px coral outlines on the GNOME dock and floating Ghostty windows.')
if args.preview:
    print('Would install Fastfetch, Papirus Dark and the local GNOME 50 desktop extension.')
    print('Super+A application browser, Super+Shift+A GNOME grid, Super+/ launcher, Super+T tiling, Super+Shift+Space float, Super+Alt+H/J/K/L focus.')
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
# GNOME 50 blurs the desktop background behind its built-in lock clock.
if path: print('Lock screen follows the desktop with GNOME blur and clock.')
if not args.skip_startup and not args.desktop_only:
    if args.preview:
        print('Would install Ares Plymouth, GDM background and account avatar and rebuild boot images.')
    elif startup.is_file():
        attempt('Ares startup',lambda: run('bash',startup,'apply'))
    else:
        print('Startup assets missing. Run from the full ares-quickstart checkout.',file=sys.stderr)
        errors.append('startup files')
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
