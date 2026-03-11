# USB Storage Device Logger

A Bash polling daemon that detects USB storage devices connected to the system, extracts serial numbers and model names, and logs them to TXT, CSV, and XLS files.

## Requirements

- **Linux** with `/sys/block/` (standard on all modern kernels)
- **Bash 4+**

No other dependencies are required. The script works out of the box using sysfs to detect USB devices and read serial/model info.

### Optional enhancements

| Tool | Package | What it adds |
|---|---|---|
| `udevadm` | `udev` / `systemd` | Better serial number detection (fallback sources `ID_SERIAL_SHORT`, `ID_SERIAL`, `ID_MODEL`) |
| `soffice` | `libreoffice` | Automatic `.xls` Excel file generation from CSV |

The script auto-detects these tools at startup and shows their status in the banner. Without them, it still fully works — it just uses sysfs-only detection and skips XLS generation.

## Usage

```bash
bash usb_watch.sh
```

Press `Ctrl+C` to stop monitoring.

### Environment Variables

| Variable | Default | Description |
|---|---|---|
| `USB_LOG_FILE` | `usb_storage_log.txt` | Plain text log (SERIAL,MODEL per line) |
| `USB_CSV_FILE` | `usb_storage_log.csv` | CSV with header row |
| `USB_XLS_FILE` | `usb_storage_log.xls` | Excel file (auto-generated from CSV) |

Example with custom paths:

```bash
USB_LOG_FILE=/var/log/usb_devices.txt bash usb_watch.sh
```

## Output Files

- **`usb_storage_log.txt`** — Append-only plain text log (`SERIAL,MODEL` per line, no header)
- **`usb_storage_log.csv`** — CSV with `SERIAL_NUMBER,MODEL_NAME` header, kept in sync with the TXT log
- **`usb_storage_log.xls`** — Excel file auto-generated via LibreOffice whenever a new device is detected (only if LibreOffice is installed)

## How It Works

1. Polls `/sys/block/sd*` every second
2. Filters to USB devices by checking if the sysfs path contains `/usb`
3. Extracts serial number and model via sysfs attributes and `udevadm`
4. Deduplicates in-session (memory) and cross-session (log file grep)
5. Appends new entries to TXT and CSV, regenerates XLS in background

## License

MIT
