"""Personal workstation profiles. Default to a non-mutating preview."""
from pathlib import Path
import argparse, json, re, shlex, os, platform, shutil, subprocess as sp, sys, tempfile

ROOT=Path(__file__).resolve().parent
C=ROOT/'cachy/workstation'
W=C/'.config/zain-workstation'
M=ROOT/'mac'
SHARED=ROOT/'shared'
NV=ROOT/'linux/nvim/.config/nvim'
HOME=Path.home().resolve()
DEPS=json.loads((ROOT/'dependencies.json').read_text())
TOOLS=DEPS['commands'].split()
PLUGINS=DEPS['plugins']
def packages(mac, apply):
    profile=DEPS['mac' if mac else 'cachy']
    pending=[]
    for group in (('brew','cask') if mac else ('pacman',)):
        names=profile[group].split()
        if mac:
            query=['brew','list','--cask' if group=='cask' else '--formula','-1']
            install=['brew','install',query[2]]
        else:
            query=['pacman','-Qq']
            install=['sudo','pacman','-S','--needed']
        present=set(sp.check_output(query,text=True).splitlines())
        missing=[n for n in names if n not in present]
        if missing:
            cmd=install+missing
            print(shlex.join(cmd))
            pending.append(cmd)
    if not pending:print('All managed packages present')
    for name in profile.get('manual','').split():
        if not shutil.which(name):print('Separate install required:',name)
    print('Optional, excluded:',profile['optional'])
    if pending and apply and input('Type INSTALL to run the listed commands: ')=='INSTALL':
        for cmd in pending:sp.run(cmd,check=True)
def pairs():
    for app,names in {'bat':'config themes/Carbonfox.tmTheme','btop':'btop.conf themes/Carbonfox.theme','dust':'config.toml','navi':'config.yaml','tealdeer':'config.toml','yazi':'theme.toml yazi.toml'}.items():
        for name in names.split():yield M/app/'.config'/app/name,W/app/name
    for name,rel in [('starship.toml','starship/.config/starship.toml'),('workstation.inc','git/.config/git/workstation.inc'),('lazygit/config.yml','lazygit/Library/Application Support/lazygit/config.yml'),('cheats/workstation.cheat','navi/.local/share/navi/cheats/workstation.cheat')]:
        yield M/rel,W/name
    for name in ['qf','play','watch-tests','keys']:yield M/'zsh/.local/bin'/name,W/'bin'/name
    for name in ['ts','ws']:yield M/'tmux/.local/bin'/name,W/'bin'/name

def sources():
    for mac,cachy in pairs():
        yield SHARED/cachy.relative_to(W),(mac,cachy)
    yield SHARED/'run-tests.py',(W/'run-tests.py',)
    yield SHARED/'nvim',(NV,M/'nvim/.config/nvim')

def parity():
    bad=[]
    for source,aliases in sources():
        if source.resolve()!=source or not source.exists():
            bad.append(str(source.relative_to(ROOT)))
            continue
        if source.parent==SHARED/'bin' and not os.access(source,os.X_OK):
            bad.append('not executable '+source.name)
        for alias in aliases:
            if not alias.is_symlink() or os.readlink(alias)!=os.path.relpath(source,alias.parent):
                bad.append(str(alias.relative_to(ROOT)))
    for name in ('init.lua','lua/integrations/ai99.lua','nvim-pack-lock.json'):
        if not (SHARED/'nvim'/name).is_file():bad.append(name)
    for root in (M/'zsh',C):
        if '--height=15' in (root/'.zshrc').read_text():bad.append(str(root))
    if bad:sys.exit('Review drift: '+', '.join(bad))
    print('PASS',sum(len(aliases) for _,aliases in sources()),'relative links, shared Neovim and picker height guard')
def mapping(mac):
    if not mac:
        for name in ['.zshrc','.tmux.conf','.config/ghostty','.config/zain-workstation']:yield name,C/name
        yield '.config/workstation-nvim',NV
        return
    yield '.config/nvim',NV
    for pkg,names in {'zsh':'.zshrc .local/bin/keys .local/bin/play .local/bin/qf .local/bin/watch-tests','tmux':'.tmux.conf .local/bin/ts .local/bin/ws','starship':'.config/starship.toml','git':'.config/git/workstation.inc','navi':'.config/navi/config.yaml .local/share/navi/cheats/workstation.cheat','ghostty':'.config/ghostty/config','fastfetch':'.config/fastfetch/config.jsonc'}.items():
        for name in names.split():yield name,M/pkg/name
    for a,b in pairs():
        if a.parts[len(M.parts)] in ('yazi','lazygit','bat','btop','dust','tealdeer'):
            yield str(a.relative_to(M/a.parts[len(M.parts)])),a
def linked(dest,src):
    return src.exists() and dest.exists() and dest.resolve()==src.resolve()

def links(mac,home,apply):
    todo=[];blocked=[]
    for rel,src in mapping(mac):
        dest=home/rel
        if not src.exists():sys.exit('Missing source '+str(src))
        if linked(dest,src):continue
        if dest.exists() or dest.is_symlink() or any(p.is_symlink() or (p.exists() and not p.is_dir()) for p in dest.parents if p!=home and home in p.parents):
            blocked.append(rel);continue
        todo.append((dest,src))
    print('New links',len(todo),'| conflicts',len(blocked))
    for rel in blocked:print('PRESERVE',rel)
    for d,s in todo:print('LINK',d.relative_to(home),'->',s.relative_to(ROOT))
    if blocked:sys.exit('Resolve conflicts manually before installing. No links written.')
    if not apply or not todo:return
    made=[]
    try:
        for d,s in todo:
            d.parent.mkdir(parents=True,exist_ok=True)
            target=os.path.relpath(s,d.parent)
            d.symlink_to(target);made.append((d,target))
            if d.resolve()!=s.resolve():raise ValueError('Link verification failed')
    except BaseException:
        for d,t in reversed(made):
            if d.is_symlink() and os.readlink(d)==t:d.unlink()
        raise
def plugins(mac,install):
    base=HOME/'.local/share'/('zinit' if mac else 'zain-workstation/zinit')
    for repo,rev in sorted(PLUGINS.items()):
        if not re.fullmatch(r'[a-zA-Z0-9_-]+/[a-zA-Z0-9_-]+',repo) or not re.fullmatch('[0-9a-f]{40}',rev):
            sys.exit('Invalid plugin lock')
        target=base/('zinit.git' if repo=='zdharma-continuum/zinit' else 'plugins/'+repo.replace('/','---'))
        if target.is_symlink() or target.exists():
            current=None
            if (target/'.git').exists() and shutil.which('git'):
                current=sp.run(['git','-C',target,'rev-parse','HEAD'],capture_output=True,text=True).stdout.strip()
            print('Pinned' if current==rev else 'Preserved existing version',repo)
            continue
        print('Missing',repo)
        if install:
            target.parent.mkdir(parents=True,exist_ok=True)
            with tempfile.TemporaryDirectory(dir=target.parent) as d:
                checkout=Path(d)/'plugin'
                sp.run(['git','init','-q',checkout],check=True)
                cmd=['git','-C',checkout]
                sp.run(cmd+['remote','add','origin','https://github.com/'+repo+'.git'],check=True)
                sp.run(cmd+['fetch','--depth=1','origin',rev],check=True)
                sp.run(cmd+['checkout','-q','--detach',rev],check=True)
                if sp.check_output(cmd+['rev-parse','HEAD'],text=True).strip()!=rev:sys.exit('Unexpected plugin revision')
                if target.exists() or target.is_symlink():sys.exit('Plugin appeared during fetch')
                checkout.rename(target)
def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('profile',choices=['mac','cachy'])
    parser.add_argument('action',nargs='?',default='plan',choices=['plan','doctor','sandbox','install','plugins','parity','deps','install-deps'])
    a=parser.parse_args()
    mac=a.profile=='mac'
    parity()
    if a.action=='parity':return
    if a.action=='sandbox':
        with tempfile.TemporaryDirectory() as d:
            home=Path(d).resolve()
            links(mac,home,True);links(mac,home,True)
            print('PASS temporary home')
        return
    if a.action in ('plugins','install','deps','install-deps'):
        if os.getuid()==0 or platform.system()!=('Darwin' if mac else 'Linux'):sys.exit('Use the intended OS as a normal user')
        if any(os.environ.get(k) and Path(os.environ[k])!=HOME/v for k,v in [('XDG_CONFIG_HOME','.config'),('XDG_DATA_HOME','.local/share'),('ZDOTDIR','')]):sys.exit('Custom home paths require review')
    if a.action in ('deps','install-deps'):return packages(mac,a.action=='install-deps')
    if a.action=='plugins':return plugins(mac,True)
    missing=[t for t in TOOLS+([] if mac else ['wl-copy','wl-paste','xdg-open']) if (not shutil.which(t) or (not mac and t in ('bat','btop','dust','navi','tldr') and not os.access('/usr/bin/'+t,os.X_OK))) and not (mac and t=='ghostty' and Path('/Applications/Ghostty.app').is_dir())]
    print('Missing commands:',', '.join(missing) or 'none')
    plugins(mac,False)
    if a.action=='install' and missing:sys.exit('Install missing tools first')
    if a.action=='doctor':
        for rel,s in mapping(mac):
            if not linked(HOME/rel,s):print('Check path',rel)
        return
    links(mac,HOME,a.action=='install')
if __name__=='__main__':main()
