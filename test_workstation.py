"""Run with python3 -B -m unittest test_workstation. Never use the host package database."""
import contextlib, io, tempfile, unittest
from pathlib import Path
from unittest.mock import patch
import workstation as w

class WorkstationTests(unittest.TestCase):
    def test_shared_files(self):
        w.parity()

    def test_stowed_mac_nvim(self):
        with tempfile.TemporaryDirectory() as d:
            root=Path(d)
            nv=root/'shared'
            mac=root/'mac/nvim/.config/nvim'
            dest=root/'nvim'
            dest.symlink_to(mac)
            for folder in (nv,mac):
                (folder/'lua/integrations').mkdir(parents=True)
                (folder/'nvim-pack-lock.json').write_text('{}')
            for name in ('init.lua','lua/integrations/ai99.lua'):
                (nv/name).touch()
                (mac/name).symlink_to(nv/name)
            with patch.object(w,'NV',nv), patch.object(w,'M',root/'mac'):
                self.assertTrue(w.linked(dest,nv))
                (mac/'nvim-pack-lock.json').write_text('changed')
                self.assertFalse(w.linked(dest,nv))
                (mac/'nvim-pack-lock.json').write_text('{}')
                (mac/'init.lua').unlink()
                (mac/'init.lua').touch()
                self.assertFalse(w.linked(dest,nv))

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
