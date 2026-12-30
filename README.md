# MS Shortcuts

See, search and add Hyprland keyboard shortcuts on [Omarchy](https://omarchy.org).

![MS Shortcuts showing a list of keyboard shortcuts](share/screenshot.png)

- Lists every shortcut Hyprland has loaded, with search, sorting and a filter for your custom commands.
- Adds shortcuts that run a command or open an application.
- Warns you when a key combination is already taken.
- Undoes the change if Hyprland rejects it.
- Follows your Omarchy theme.

## Requirements

- Omarchy 4 or later, which configures Hyprland in Lua.
- Hyprland 0.55 or later, included with Omarchy 4.

Tested on Omarchy 4.6.0 with Hyprland 0.57.2. Adding shortcuts does not work on earlier Omarchy versions or on Hyprland without Omarchy.

## Install

```bash
sudo pacman -S --needed base-devel cmake git glib2 gtk3 libxkbcommon qt6-base qt6-declarative
git clone https://github.com/maxisanchezp/ms-shortcuts.git
cd ms-shortcuts
bin/build
cmake --install build --prefix ~/.local
```

Open **MS Shortcuts** from the launcher, or run `ms-shortcuts`.

## Usage

| Keys | Action |
|---|---|
| `Ctrl + N` | New shortcut |
| `Ctrl + F` | Search |
| `Ctrl + T` | Show only custom commands |
| `Ctrl + R` | Refresh |
| `F1` | Help |
| `Ctrl + Q` | Quit |

## What it changes

The first time you save a shortcut, the app:

1. Creates `~/.config/hypr/ms-shortcuts.lua`, where it keeps the shortcuts you add.
2. Copies `~/.config/hypr/bindings.lua` to `bindings.lua.bak.<timestamp>`.
3. Adds a line to the end of `bindings.lua` that loads `ms-shortcuts.lua`.

After that it only adds lines to `ms-shortcuts.lua`. To change or remove a shortcut, edit that file.

## Uninstall

Run this from the cloned folder:

```bash
xargs rm < build/install_manifest.txt
```

To remove your shortcuts too, delete `~/.config/hypr/ms-shortcuts.lua` and the line that loads it in `bindings.lua`.

## Development

```bash
bin/test
```

## License

[MIT](LICENSE)

Built from the Omarchy app templates (Omacut, Monologue and the other Omarchy apps) by David Heinemeier Hansson, under the same license.
