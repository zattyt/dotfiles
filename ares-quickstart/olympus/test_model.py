"""Run with /usr/bin/python3 -B test_model.py. No live desktop changes."""

import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import model as m


class Profiles(unittest.TestCase):
    def setUp(self):
        sandbox = tempfile.TemporaryDirectory()
        self.addCleanup(sandbox.cleanup)
        root = Path(sandbox.name)
        stub = patch.multiple(
            m,
            PROFILE=root / "profile.json",
            BACKUPS=root / "backups",
            EXT=root / "extension",
            GHOST=root / "ghostty",
            LAUNCHER=root / "Olympus.desktop",
            WELCOME=root / "welcome.desktop",
            MARKER=root / "welcomed",
            DATA=root,
        )
        stub.start()
        self.addCleanup(stub.stop)
        m.install("last-train", "Last-Train.png", "fracture", 10)
        m.write(m.EXT / "identity.json", '{"bg":"#192334"}')
        m.write(m.EXT / "menu.css", "")
        base = root / "dotfiles"
        m.write(base, "font-size = 14")
        m.write(m.GHOST / "last-train.ghostty", "original")
        (m.GHOST / "last-train-base.ghostty").symlink_to(base)
        (m.GHOST / "config.ghostty").symlink_to("last-train.ghostty")

    def test_welcome_once(self):
        self.assertIn("--welcome", m.WELCOME.read_text())
        m.MARKER.touch()
        m.WELCOME.unlink()
        m.install("last-train", "Last-Train.png", "fracture", 10)
        self.assertFalse(m.WELCOME.exists())
        self.assertEqual(m.load(m.PROFILE), m.DEFAULT)

    def test_invalid(self):
        for data in [
            dict(gap=99),
            dict(opacity=True),
            dict(theme="invalid"),
            dict(command="no"),
            dict(version=2),
        ]:
            with self.assertRaises(ValueError):
                m.validate(dict(m.DEFAULT, **data))

    def test_backup(self):
        updated = dict(m.DEFAULT, opacity=61, border=2, gap=17, meters=False)
        m.apply(m.DEFAULT, updated)
        self.assertEqual(m.load(next(m.BACKUPS.iterdir())), m.DEFAULT)
        self.assertEqual(m.load(m.PROFILE), updated)
        self.assertIn("0.61", (m.GHOST / "last-train.ghostty").read_text())
        self.assertEqual((m.GHOST / "last-train-base.ghostty").read_text(), "font-size = 14")
        self.assertEqual(json.loads((m.EXT / "identity.json").read_text())["gap"], 17)

    def test_rollback(self):
        with patch.object(m, "files", side_effect=[RuntimeError("test"), None]):
            with self.assertRaises(RuntimeError):
                m.apply(m.DEFAULT, dict(m.DEFAULT, opacity=64, actions=False))
        self.assertEqual(m.load(m.PROFILE), m.DEFAULT)
        self.assertEqual((m.GHOST / "last-train.ghostty").read_text(), "original")


if __name__ == "__main__":
    unittest.main()
