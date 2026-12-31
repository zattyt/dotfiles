# Obsidian themes

**Ayu Dark** matches the [Neovim](../stripped/init.lua) and [tmux](../stripped/tmux.conf) work profiles. **Kanagawa Wave** uses the [Kanagawa Wave palette](https://github.com/rebelot/kanagawa.nvim) with brighter comments and Crystal Blue active tabs. Both use the same layout and install independently of the workstation setup.

## Install

1. If a community theme named **Ayu Dark** is already installed, back up its folder outside the vault and remove it before installing this version. Both use the same folder name. Avoid community updates for this custom copy.
2. Copy `Ayu Dark`, `Kanagawa Wave`, or both folders into your vault's `.obsidian/themes/` directory. Create the directory if needed. In Finder, press Command + Shift + . to show hidden folders.
3. Confirm that each copied folder directly contains `manifest.json` and `theme.css`.
4. In **Settings → Appearance**, set the base color scheme to **Dark** and choose **Ayu Dark** or **Kanagawa Wave**. Reopen the vault if needed.
5. Optionally copy [the sample note](Ayu-Dark-Sample.md) into your vault to compare Live Preview and Reading view.

Choose **Default** to revert. No plugins or extra fonts are required.

## Palette and fonts

Ayu Dark syntax colors follow Shatur/neovim-ayu at 76dbf939b38e03ac5f9bd711ab3e434999f715c8.
Obsidian token categories differ from Tree-sitter. Body and interface fonts follow your preferences.
GoMono Nerd Font Mono is preferred for code if installed and no monospace override is set.
Mobile retains standard tab handling. Light mode uses Obsidian defaults.
