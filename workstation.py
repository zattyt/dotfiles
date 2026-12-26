"""Personal workstation profiles. Default to a non-mutating preview."""
from pathlib import Path
import argparse, os, platform, shutil, subprocess as sp, sys, tempfile

ROOT=Path(__file__).resolve().parent
C=ROOT/'cachy/workstation'
W=C/'.config/zain-workstation'
M=ROOT/'mac'
NV=ROOT/'linux/nvim/.config/nvim'
HOME=Path.home().resolve()
TOOLS='git zsh starship ghostty fastfetch nvim tmux sesh fzf fd rg eza bat zoxide yazi lazygit delta difft btop dust navi tldr rga jq yq uv make cmake ctest c++ watchexec shellcheck'.split()
PLUGINS='zdharma-continuum/zinit zsh-users/zsh-completions Aloxaf/fzf-tab zsh-users/zsh-autosuggestions zsh-users/zsh-syntax-highlighting'.split()
def pairs():
    for app,names in {'bat':'config themes/Carbonfox.tmTheme','btop':'btop.conf themes/Carbonfox.theme','dust':'config.toml','navi':'config.yaml','tealdeer':'config.toml','yazi':'theme.toml yazi.toml'}.items():
        for name in names.split():yield M/app/'.config'/app/name,W/app/name
    for name,rel in [('starship.toml','starship/.config/starship.toml'),('workstation.inc','git/.config/git/workstation.inc'),('lazygit/config.yml','lazygit/Library/Application Support/lazygit/config.yml'),('cheats/workstation.cheat','navi/.local/share/navi/cheats/workstation.cheat')]:
        yield M/rel,W/name
    for name in ['qf','play','watch-tests']:yield M/'zsh/.local/bin'/name,W/'bin'/name
def parity():
    bad=[str(a.relative_to(ROOT)) for a,b in pairs() if a.read_bytes()!=b.read_bytes()]
    for root in (M/'zsh',C):
        if '--height=15' in (root/'.zshrc').read_text():bad.append(str(root))
    if bad:sys.exit('Review drift: '+', '.join(bad))
    print('PASS',len(list(pairs())),'shared files and picker height guard')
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
def links(mac,home,apply):
    todo=[];blocked=[]
    for rel,src in mapping(mac):
        dest=home/rel
        if not src.exists():sys.exit('Missing source '+str(src))
        if dest.resolve()==src.resolve():continue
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
    for repo in PLUGINS:
        target=base/('zinit.git' if repo==PLUGINS[0] else 'plugins/'+repo.replace('/','---'))
        if target.is_dir():
            print('Existing',repo);continue
        print('Missing',repo)
        if install:
            if target.is_symlink() or target.exists():sys.exit('Preserving '+str(target))
            target.parent.mkdir(parents=True,exist_ok=True)
            sp.run(['git','clone','--depth=1','https://github.com/'+repo+'.git',target],check=True)
def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('profile',choices=['mac','cachy'])
    parser.add_argument('action',nargs='?',default='plan',choices=['plan','doctor','sandbox','install','plugins','parity'])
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
    if a.action in ('plugins','install'):
        if os.getuid()==0 or platform.system()!=('Darwin' if mac else 'Linux'):sys.exit('Use the intended OS as a normal user')
        if any(os.environ.get(k) and Path(os.environ[k])!=HOME/v for k,v in [('XDG_CONFIG_HOME','.config'),('XDG_DATA_HOME','.local/share'),('ZDOTDIR','')]):sys.exit('Custom home paths require review')
    if a.action=='plugins':return plugins(mac,True)
    missing=[t for t in TOOLS+([] if mac else ['wl-copy','wl-paste','xdg-open']) if not shutil.which(t) and not (mac and t=='ghostty' and Path('/Applications/Ghostty.app').is_dir())]
    print('Missing commands:',', '.join(missing) or 'none')
    plugins(mac,False)
    if a.action=='install' and missing:sys.exit('Install missing tools first')
    if a.action=='doctor':
        for rel,s in mapping(mac):
            if (HOME/rel).resolve()!=s.resolve():print('Check path',rel)
        return
    links(mac,HOME,a.action=='install')
if __name__=='__main__':main()
