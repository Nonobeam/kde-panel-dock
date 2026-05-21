# Nonobeam Panel Dock

A minimal floating dock Plasma 6 applet — pinned launchers + running windows, icon-only with hover magnification.

![Plasma 6](https://img.shields.io/badge/Plasma-6.0%2B-blue) ![License](https://img.shields.io/badge/license-GPL--3.0--or--later-green)

## Features

- Floating panel with dodge-windows behaviour
- Pinned app launchers and running window tasks in one unified list
- Hover magnification with smooth neighbour scaling (macOS-style)
- Drag to reorder icons, drag upward to unpin
- Running dot indicator for open windows
- Fully transparent background (no Plasma panel chrome)
- Configurable icon size, spacing, padding, corner radius, scale, opacity, and hover lift

## Requirements

- KDE Plasma 6.0+
- Qt 6 / QML

## Installation

### From source

```bash
kpackagetool6 --install . --type Plasma/Applet
```

To update after changes:

```bash
kpackagetool6 --upgrade . --type Plasma/Applet
```

### Manual

Copy the directory to `~/.local/share/plasma/plasmoids/per.nonobeam.paneldock/`.

## Usage

1. Right-click your panel → **Add Widgets** → search for **Nonobeam Panel Dock**.
2. Add it to a panel (bottom edge recommended).
3. The panel will automatically switch to floating / dodge-windows / center-aligned / fit-content.
4. Use the **+** button on the dock to add launchers via file picker.
5. Use the gear icon to open the configuration dialog.
6. Drag an icon horizontally to reorder; drag it upward to remove it from the dock.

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
│       ├── TaskIcon.qml     # Per-icon delegate (magnification, drag, click)
│       └── config/
│           └── configGeneral.qml
└── metadata.json
```

## License

GPL-3.0-or-later — see [LICENSE](https://www.gnu.org/licenses/gpl-3.0.html).
