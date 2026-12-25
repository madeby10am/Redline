<p align="center"><img src="docs/icon.png" width="128" alt="Redline icon"></p>

<h1 align="center">Redline</h1>

<p align="center">A tiny macOS menu bar monitor for CPU, memory, chip temperature and fans.<br>
Color-coded so you can tell at a glance when your Mac is heading into the red.</p>

<p align="center"><img src="docs/menu-bar-styles.png" width="700" alt="Menu bar styles"></p>

## Download

**[⬇ Download Redline for Mac](https://github.com/madeby10am/Redline/releases/latest/download/Redline-1.1.dmg)**

Works on macOS 14 Sonoma or newer, on both Apple Silicon and Intel Macs.

## Install

1. Open `Redline-1.1.dmg` and drag **Redline** into **Applications**.
2. Open Redline from Applications.
3. The first time you open it, macOS says it can't verify the developer, because the app isn't notarized by Apple. Go to **System Settings → Privacy & Security**, scroll down, click **Open Anyway** next to Redline, and confirm.

   If you'd rather use Terminal, this does the same thing:

   ```bash
   xattr -dr com.apple.quarantine /Applications/Redline.app
   ```

Redline turns on **Open at login** the first time it runs. You can switch that off in its panel.

## What it shows

| | Fine | Getting high | Way too high |
|---|---|---|---|
| **CPU** | 🟢 under 60% | 🟡 60–90% | 🔴 90% and up |
| **Memory** | 🟢 under 85% | 🟡 85–95% | 🔴 95% and up |
| **Chip temp** | 🔵 under 70°C | 🟡 70–90°C | 🔴 90°C and up |

Click the menu bar item to see the exact numbers, 2-minute graphs, fan speed, and these settings:

- **Menu bar style**: Gauges (three dials with icons), Full (graph and numbers), Squares (three small graphs) or Compact (CPU only)
- **Open at login**
- Shortcuts to Activity Monitor and Quit

Redline checks your stats every 2 seconds and uses well under 1% CPU.

## Build from source

You need the Xcode Command Line Tools (`xcode-select --install`).

```bash
./build.sh           # builds build/Redline.app and dist/Redline-1.1.dmg
./build.sh install   # also installs to /Applications and launches it
```

Temperatures come from the Apple Silicon HID sensors, and fan speeds come from the SMC. On Intel Macs the temperature readout may be hidden.

## License

MIT
