"""Run with python3 -B -m unittest test_workstation. Never use the host package database."""
import contextlib, io, tempfile, unittest
from pathlib import Path
from unittest.mock import patch
import workstation as w

class WorkstationTests(unittest.TestCase):
    def test_shared_files(self):
        w.parity()

    def test_existing_neovim_links(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d)
            for profile in [w.NV,w.M/'nvim/.config/nvim']:
                dest=root/'nvim'
                dest.symlink_to(profile)
                self.assertTrue(w.linked(dest,w.SHARED/'nvim'))
                self.assertEqual((dest/'nvim-pack-lock.json').resolve(),w.SHARED/'nvim/nvim-pack-lock.json')
                dest.unlink()

    def test_shared_aliases(self):
        for source,aliases in w.sources():
            for alias in aliases:
                self.assertTrue(alias.samefile(source))
                self.assertFalse(alias.readlink().is_absolute())

    def test_identical_copy_is_drift(self):
        with tempfile.TemporaryDirectory() as d:
            real=w.SHARED/'starship.toml'
            copy=Path(d)/'starship.toml'
            copy.write_bytes(real.read_bytes())
            self.assertFalse(w.linked(copy,real))

    def test_sandbox(self):
        for mac in (True, False):
            with tempfile.TemporaryDirectory() as d, contextlib.redirect_stdout(io.StringIO()):
                root=Path(d).resolve()
                conflict=root/'.tmux.conf'
                conflict.write_text('keep')
                with self.assertRaises(SystemExit):
                    w.links(mac,root,True)
                self.assertEqual(list(root.iterdir()),[conflict])
                self.assertEqual(conflict.read_text(),'keep')
                conflict.unlink()
                w.links(mac,root,True)
                w.links(mac,root,True)
                for name,src in w.mapping(mac):
                    self.assertEqual((root/name).resolve(strict=True),src.resolve(strict=True))

    def test_package_plans(self):
        for profile in ('mac','cachy'):
            mac=profile=='mac'
            def listing(cmd,**kw):
                key=('cask' if '--cask' in cmd else 'brew') if mac else 'pacman'
                return w.DEPS[profile][key].replace('starship ','').replace(' ','\n')
            with patch.object(w.sp,'check_output',side_effect=listing), patch.object(w.sp,'run') as run, patch('builtins.input',side_effect=['','INSTALL']):
                w.packages(mac,False)
                w.packages(mac,True)
                run.assert_not_called()
                w.packages(mac,True)
                expected=['brew','install','--formula','starship'] if mac else ['sudo','pacman','-S','--needed','starship']
                run.assert_called_once_with(expected,check=True)

    def test_plugin_preservation(self):
        with tempfile.TemporaryDirectory() as d, patch.object(w,'HOME',Path(d)), patch.object(w.sp,'run') as run:
            for mac in (True,False):
                for name in w.PLUGINS:
                    base=Path(d)/'.local/share'/('zinit' if mac else 'zain-workstation/zinit')
                    folder=base/('zinit.git' if name.endswith('/zinit') else 'plugins/'+name.replace('/','---'))
                    folder.mkdir(parents=True)
                w.plugins(mac,True)
            run.assert_not_called()
