# System Stats

CPU, memory and disk usage in the Omarchy bar, with a live detail card on click.

The bar shows three compact readings, in the same visual weight as the stock
status icons:

```
CPU 17%   RAM 42%   DISK 6%
```

Clicking opens a card with per-core CPU load, a used/cached/free memory
breakdown and per-volume disk usage. Right-click forces an immediate refresh;
`r` refreshes while the card is open; `Esc` closes it.

## Files

| File | Purpose |
|------|---------|
| `Panel.qml` | Bar widget, popup card, polling |
| `Model.js` | `/proc/stat`, `/proc/meminfo` and `df` parsers (pure functions) |
| `i18n/en.json` | Strings |
| `tests/model.test.js` | Parser tests: `node tests/model.test.js` |

## Data sources

- CPU: `/proc/stat`, sampled every 2 s; usage is the delta between samples,
  per core and overall.
- Memory: `/proc/meminfo`; `used = MemTotal - MemAvailable`, and the card splits
  the remainder into cached and free so the three add up to the total.
- Disk: `df -B1 -P / /home /boot` every 30 s, duplicate devices removed.

Nothing is fetched from the network and no shell interpolation is involved.

## Settings

Per-widget settings live in the widget's `shell.json` layout entry:

```json
{
  "id": "matandreoli.system-stats",
  "showCpu": true,
  "showMemory": true,
  "showDisk": true
}
```

The same keys are exposed in the widget settings UI from `manifest.json`.

## Moving it

```bash
omarchy bar move matandreoli.system-stats --section right
```

The widget also handles a vertical bar: the three metrics stack, icon over
value.
