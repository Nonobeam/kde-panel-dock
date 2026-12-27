# Nonobeam Panel Dock

A minimal floating dock Plasma 6 applet — pinned launchers + running windows, icon-only with hover magnification.

![Plasma 6](https://img.shields.io/badge/Plasma-6.0%2B-blue) ![License](https://img.shields.io/badge/license-GPL--3.0--or--later-green)

## Features

- Floating panel with dodge-windows behaviour
- Pinned app launchers and running window tasks in one unified list
- Smooth magnification and lift for the hovered icon
- Grouped window cycling, paged previews and a right-click task menu
- Drag to reorder icons, drag upward to unpin
- Running dot indicator for open windows
- Fully transparent background (no Plasma panel chrome)
- Configurable icon size, spacing, padding, corner radius, scale, opacity, and hover lift

## Requirements

- KDE Plasma 6.0+
- Qt 6 / QML
- `kpackagetool6` — ships with `plasma-framework` (usually pre-installed)

## Installation

### Option A — clone & install (recommended)

```bash
git clone git@github.com:Nonobeam/kde-panel-dock.git
cd kde-panel-dock
kpackagetool6 --install . --type Plasma/Applet
```

Then restart Plasma to pick up the new widget:

```bash
plasmashell --replace &
```

### Option B — manual copy

```bash
git clone git@github.com:Nonobeam/kde-panel-dock.git
mkdir -p ~/.local/share/plasma/plasmoids/
cp -r kde-panel-dock ~/.local/share/plasma/plasmoids/per.nonobeam.paneldock
plasmashell --replace &
```

### Uninstall

```bash
kpackagetool6 --remove per.nonobeam.paneldock --type Plasma/Applet
```

### Update after pulling new changes

```bash
cd kde-panel-dock
git pull
kpackagetool6 --upgrade . --type Plasma/Applet
plasmashell --replace &
```

## Adding the dock to your desktop

1. Right-click an empty area of the desktop or panel → **Add Widgets**.
2. Search for **Nonobeam Panel Dock** and drag it onto an existing panel, or add a new empty panel first (**Add Panel → Empty Panel**).
3. Bottom-edge placement is recommended — the applet auto-configures the panel to floating / dodge-windows / center-aligned / fit-content on first load.
4. Use the small **+** button on the dock to pin apps via the file picker.
5. Use the gear icon (⚙) to open the configuration dialog.
6. Drag an icon **horizontally** to reorder; drag it **upward** to unpin it.

## Working with windows

- **Click** a pinned app to launch it. For one running window, click to focus or restore it, or to minimize it when active. Click a group repeatedly to cycle through its windows.
- **Hover** over a running app to see previews without taking focus. Click a card to activate the window or its close button to close it. Use the arrows for groups that span multiple pages.
- **Right-click** to pin or unpin an app, open a new window, or use the available window actions.

The dock follows the current virtual desktop and activity. Switching either cancels pending gestures and closes previews. Windows assigned to all desktops are included. Closing one closes it everywhere. If a group changes during a close request, the dock may stop early to avoid closing a replacement window.

Live thumbnails require KDE screencasting and PipeWire support. When capture is unavailable, the dock shows the application icon and window title instead.

## Configuration

| Setting | Default | Description |
|---|---|---|
| Icon size | 48 px | Base size before magnification |
| Icon spacing | 6 px | Gap between icons |
| Corner radius | 16 px | Background pill radius |
| Horizontal padding | 10 px | Left/right inset |
| Vertical padding | 8 px | Top/bottom inset |
| Hover scale | 1.4× | Max scale of hovered icon |
| Background opacity | 0.88 | 0.0 – 1.0 |
| Hover lift | 0 px | Extra upward shift on hover |

## Project structure

```
.
├── contents/
│   ├── config/
│   │   ├── config.qml       # Config pages declaration
│   │   └── main.xml         # KConfig schema & defaults
│   ├── icons/
│   │   └── per.nonobeam.paneldock.svg
│   └── ui/
│       ├── main.qml         # Dock root, task model, panel wiring
│       ├── TaskIcon.qml     # Task input, actions and preview popup
│       ├── DockWindowPreview.qml  # Window card and fallback icon
│       ├── NonobeamStream.qml     # Optional PipeWire thumbnail
│       └── config/
│           └── configGeneral.qml
└── metadata.json
```

## License

GPL-3.0-or-later — see [LICENSE](https://www.gnu.org/licenses/gpl-3.0.html).
