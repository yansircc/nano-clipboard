# Nano-clipboard

A minimal clipboard manager for macOS. Single file, zero dependencies, ~460 lines of Swift.

Text and image history in a keyboard-driven bottom sheet panel.

## Install

### Download binary (universal)

Grab the latest release from [Releases](https://github.com/yansircc/nano-clipboard/releases), then:

```bash
tar xzf nano-clipboard-macos-universal.tar.gz
sudo cp nano-clipboard /usr/local/bin/
```

### Build from source

```bash
git clone https://github.com/yansircc/nano-clipboard.git
cd nano-clipboard
swift build -c release
sudo cp .build/release/nano-clipboard /usr/local/bin/
```

## Usage

```bash
nano-clipboard          # starts in background, prints PID, returns immediately
nano-clipboard --foreground  # stays attached (for debugging)
```

Press **⌘⇧V** to toggle the panel. A menu bar icon also appears for click access.

### Keyboard

| Key | Action |
|-----|--------|
| ⌘⇧V | Toggle panel |
| ↑ ↓ | Navigate within column |
| ← → | Jump between columns |
| ↩ | Paste selected item + close |
| ⌫ | Delete selected item |
| ⎋ | Clear search / close |
| ⌘Q | Quit |

Type anything to search and filter.

### Stop

```bash
pkill nano-clipboard
```

Or press **⌘Q** while the panel is open.

## Start on login

```bash
mkdir -p ~/Library/LaunchAgents

cat > ~/Library/LaunchAgents/com.nano-clipboard.plist << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN"
  "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.nano-clipboard</string>
    <key>ProgramArguments</key>
    <array>
        <string>/usr/local/bin/nano-clipboard</string>
        <string>--foreground</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
</dict>
</plist>
EOF

# Enable
launchctl load ~/Library/LaunchAgents/com.nano-clipboard.plist

# Disable
launchctl unload ~/Library/LaunchAgents/com.nano-clipboard.plist
```

## What it does

- Polls the system clipboard every 0.5s
- Stores up to 50 items (text and images)
- Persists history to `~/.nano-clipboard/` (JSON + PNG files)
- Deduplicates text entries
- Restores focus to the previous app after selection
- Full-width bottom sheet with 3-column list layout

## What it doesn't do

- No cloud sync — local persistence only
- No global paste (writes to clipboard, you ⌘V yourself)
- No rich text — plain text and images only
- No Accessibility permission required for basic operation

## Requirements

- macOS 14+
- Swift 5.9+

## License

MIT
