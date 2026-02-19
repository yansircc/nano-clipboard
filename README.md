# Nano-clipboard

A minimal clipboard manager for macOS. Single file, zero dependencies, ~370 lines of Swift.

Text and image history in a keyboard-driven bottom sheet panel.

## Install

### Download binary (universal)

Grab the latest release from [Releases](https://github.com/yansir/nano-clipboard/releases), then:

```bash
tar xzf nano-clipboard-macos-universal.tar.gz
cp nano-clipboard /usr/local/bin/
```

### Build from source

```bash
git clone https://github.com/yansir/nano-clipboard.git
cd nano-clipboard
swift build -c release
cp .build/release/nano-clipboard /usr/local/bin/
```

## Usage

Run `nano-clipboard` — a menu bar icon appears. Press **⌘⇧V** to toggle the panel.

The panel slides up from the bottom edge as a full-width bottom sheet showing your clipboard history in a 3-column list.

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

## What it does

- Polls the system clipboard every 0.5s
- Stores up to 50 items (text and images)
- Deduplicates text entries
- Restores focus to the previous app after selection

## What it doesn't do

- No persistence across restarts
- No global paste (writes to clipboard, you ⌘V yourself)
- No rich text — plain text and images only
- No Accessibility permission required for basic operation

## Requirements

- macOS 14+
- Swift 5.9+

## License

MIT
