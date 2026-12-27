# Personal dotfiles

macOS and CachyOS use the same `main` branch at `~/dotfiles`. The [workstation guide](WORKSTATION.md) covers dependencies, first install, existing Stow links and rollback.

## Check a machine

Run from the permanent checkout. Use `profile=mac` on macOS or `profile=cachy` on CachyOS.

```sh
cd ~/dotfiles
profile=mac
git status -sb
sh setup.sh "$profile" sandbox
sh setup.sh "$profile" deps
sh setup.sh "$profile" doctor
python3 -B -m unittest test_workstation
```

The sandbox tests a fresh install twice in a temporary home. Review doctor output for missing commands, unexpected link targets and plugin versions. The unit tests print simulated installation commands for both platforms.

For a fresh checkout, follow the guide before installing. Avoid wildcard Stow commands. Existing Stow links that resolve to the expected files can stay.

## Make a change

1. Start on a clean `main` and run `git pull --ff-only`.
2. Edit [shared](shared/) for both machines. Edit the platform profile for terminal, shell, tmux or desktop differences. Keep generated wallpaper colors local.
3. Run the checks above. Review `git status --short`, stage only the intended paths and inspect `git diff --cached` before committing and pushing.
4. On the other machine run `git pull --ff-only` from a clean `main`. Run the checks for that profile and reload affected applications. New tools and new home links may require separate setup.

If Git reports divergent history, preserve local changes and inspect the commits before continuing.
