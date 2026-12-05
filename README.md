# Multi-Monitor Brightness

KDE Plasma 6 widget for adjusting the brightness of all monitors.

- Uses the hardware brightness control via `kscreen-doctor` when available (DDC/CI).
- Falls back to software dimming for outputs without brightness control.
- Shows a mini layout map of the physical monitor arrangement, with position
  labels (e.g. 左中 / 中上 / 右上) and resolution for each monitor.
- Brightness values are saved to `~/.config/multimonitor-brightness/config.json`
  and restored after KWin restarts.

## Install

```bash
cp -r . ~/.local/share/plasma/plasmoids/org.kde.plasma.multimonitor-brightness/
```

Then restart Plasma:

```bash
systemctl --user restart plasma-plasmashell.service
```

## Requirements

- KDE Plasma 6 on Wayland
- `kscreen-doctor`

## Configuration

Monitor brightness and dimming values are stored in
`~/.config/multimonitor-brightness/config.json`.
