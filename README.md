# Script Bar

Put the output of any script in your KDE Plasma 6 panel, with a dropdown menu of actions.
Compatible with [xbar](https://xbarapp.com/) / BitBar / SwiftBar and [Argos](https://github.com/p-e-w/argos)
plugins, so thousands of existing plugins work as they are.

![The popup of the bundled format demo](screenshots/popup.png)

## Features

- **Any language:** the plugin is just an executable (shell, Python, Ruby, Node...) that prints text.
- **Panel text with icon and color**; several lines before `---` take turns in the panel.
  In the system tray only the icon is shown.
- **Dropdown menu** with separators, nested submenus, colors, fonts, icons (`iconName=` freedesktop icons or
  `image=` base64 pictures), bold/italic/colored text (Pango markup from Argos, ANSI colors), checked and disabled
  items, tooltips.
- **Actions:** open links (`href=`), run commands in the background or in your terminal
  (`bash=` / `shell=` with `param1=`...), re-run the plugin (`refresh=true`).
- **Refresh interval from the file name**, like xbar: `cpu.10s.sh`, `weather.15m.py`, `backup.1h.sh`. Plugins
  without an interval run when the popup opens. Middle-click the panel text to run now.
- **Plugin variables** from `<plugin>.vars.json` (xbar), environment variables plugins look for
  (`XBARDarkMode`, `BitBar`, `ARGOS_VERSION`, `ARGOS_MENU_OPEN`).
- **Errors are visible:** a failing plugin shows a warning icon and its error message.
- Example plugins included; English and Polish.

One widget runs one plugin: add the widget several times for several plugins.

## Writing a plugin

```sh
#!/usr/bin/env bash
# ~/scripts/disk.5m.sh  - runs every 5 minutes
pct=$(df --output=pcent / | tail -1 | tr -dc 0-9)
echo "/ ${pct}% | iconName=drive-harddisk"   # panel
echo "---"                                   # dropdown starts here
echo "Open Filelight | bash=filelight param1=/ terminal=false"
echo "Details"
echo "--$(df -h / | tail -1) | font=monospace"
echo "Refresh | refresh=true"
```

Make it executable (`chmod +x`), then choose it in the widget settings. Each line can end with
`| key=value ...` parameters:

| Parameter | |
|---|---|
| `href=URL` | open a link |
| `bash=CMD param1=A param2=B` (or `shell=`) | run a command; `terminal=false` runs it in the background (default: in a terminal) |
| `refresh=true` | run the plugin again after the click |
| `color=#hex` / name, `font=`, `size=` | text look |
| `iconName=` (Argos), `image=` / `templateImage=` (base64 PNG/JPEG/GIF) | icon |
| `length=N`, `trim=false` | cut long text / keep spaces |
| `checked=true`, `disabled=true`, `tooltip=`, `dropdown=false`, `alternate=true` (hidden), `ansi=true`, `useMarkup=false` | |

`---` is a separator, `--` in front of a line puts it in the submenu of the line above (`----` one level deeper,
`-----` a separator inside a submenu). Quote values that contain spaces: `tooltip='two words'`.

Not supported: macOS-only parameters (`sfimage`, `webview`, keyboard shortcuts), `emojize` shortcodes (`:smile:`;
plain emoji work), Argos `eval=`.

## Requirements

- KDE Plasma 6
- Python 3 (standard library only)

## Installation

**From the [KDE Store](https://store.kde.org/p/2383316):** right-click the panel, *Add Widgets...*,
*Get New Widgets...*, search for "Script Bar".

**From a release:** download the `.plasmoid` file from
[Releases](https://github.com/spidero/scriptbar-plasmoid/releases) and run

```sh
kpackagetool6 -t Plasma/Applet -i script-bar-<version>.plasmoid
```

(use `-u` instead of `-i` to upgrade). Then add the widget to a panel and choose a script in its settings
(by default it runs the bundled `system.10s.sh` example).

**From source:**

```sh
git clone https://github.com/spidero/scriptbar-plasmoid.git
cd scriptbar-plasmoid
tools/install.sh
```

## Settings

| Setting | Default | |
|---|---|---|
| Script | bundled `system.10s.sh` | any executable; *Example scripts* opens the bundled ones |
| Run every | from the file name | override in seconds |
| Also run when the popup opens | on | |
| Stop the script after | 30 s | |
| Switch panel lines every | 5 s | when the plugin prints several lines before `---` |
| Maximum panel width | 15 grid units | |
| Terminal command | `konsole -e` | for `terminal=true` actions, e.g. `kitty`, `alacritty -e` |

## Security

Script Bar runs the script you choose, as you, and the commands its menu items ask for when you click them.
Only use plugins you have read or trust, exactly as with xbar or Argos.

## Development

```sh
python3 -m unittest discover -s tests   # parser and runner tests
tools/i18n.py extract && tools/i18n.py update && tools/i18n.py check   # translations
tools/install.sh                        # install / upgrade for the current user
plasmawindowed io.github.spidero.scriptbar   # run in a window
tools/build.sh                          # dist/script-bar-<version>.plasmoid
```

A widget already on a panel keeps the old QML in memory: restart Plasma after an upgrade
(`systemctl --user restart plasma-plasmashell`).

Releases: set `Version` in `package/metadata.json`, tag `vX.Y.Z`; CI attaches the `.plasmoid` to the GitHub release.

## Support

Script Bar is free and open source. If it is useful to you, you can support its development:

- [GitHub Sponsors](https://github.com/sponsors/spidero)
- [PayPal](https://paypal.me/spidero)

Support is a voluntary donation and does not buy features or priority. Bug reports and ideas are welcome in
[Issues](https://github.com/spidero/scriptbar-plasmoid/issues).

## License

GPL-3.0-or-later
