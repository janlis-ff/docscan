<div align="center">

# ◆ docscan

**Scan paper to PDF without leaving the terminal.**

An animated, mouse-friendly terminal UI for any SANE scanner: flatbed or document feeder,
page by page, with optional OCR. A single bash script that needs no daemon or Python.

[![CI](https://github.com/janlis-ff/docscan/actions/workflows/ci.yml/badge.svg)](https://github.com/janlis-ff/docscan/actions/workflows/ci.yml)
[![ShellCheck](https://img.shields.io/badge/shellcheck-clean-brightgreen)](https://www.shellcheck.net/)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](LICENSE)
![Bash 5+](https://img.shields.io/badge/bash-5%2B-4EAA25?logo=gnubash&logoColor=white)

<img src="docs/screen-scanning.svg" alt="docscan scanning a page: animated scanner glass and progress bar" width="720">

</div>

## Why

`scanimage` is powerful but blind: no progress, no page list, no undo. GUI scan apps are fine
until you're on a headless box or an SSH session, or you just want to stay in the terminal.
docscan sits in between. Put a sheet in, press <kbd>Enter</kbd>, repeat, then save one tidy PDF.

## Features

- **Live scanner animation**: a light bar sweeps across the "glass" with real progress and an ETA
- **Page by page or the whole stack**: flatbed, automatic document feeder and duplex (`scanimage --batch` under the hood)
- **Fix mistakes before saving**: undo the last page or click any page number to remove it
- **Searchable PDFs** with OCR via [ocrmypdf](https://github.com/ocrmypdf/OCRmyPDF), using only the tesseract languages you have installed
- **Mouse and keyboard**: click buttons and settings, scroll to change values, or never touch the mouse
- **Picks up your scanner's real capabilities**: modes, resolutions and sources come from the device, not a hard-coded list
- **Works on most distros**: three PDF backends (libtiff, img2pdf, ImageMagick) and no GNU-only tools
- **`--doctor`** checks your setup and prints the exact install command for your package manager
- **`--demo`** lets you try everything without a scanner
- **English and Polish** interface, picked from your locale

<table>
<tr>
<td><img src="docs/screen-pages.svg" alt="Four pages scanned, three of them from the document feeder"></td>
<td><img src="docs/screen-saved.svg" alt="PDF saved dialog"></td>
</tr>
</table>

## Install

**One-liner** (installs into `~/.local`, no root needed):

```bash
curl -fsSL https://raw.githubusercontent.com/janlis-ff/docscan/main/install.sh | bash -s -- --deps
```

`--deps` asks before installing SANE and libtiff with your package manager. Add `--ocr` to include OCR.

**From a clone:**

```bash
git clone https://github.com/janlis-ff/docscan && cd docscan
./install.sh              # ~/.local, or: sudo make install  (→ /usr/local)
```

**Arch Linux:** a `PKGBUILD` is in [`packaging/aur`](packaging/aur).

### Dependencies

| | Debian / Ubuntu | Fedora / RHEL | Arch | openSUSE | Alpine | macOS (Homebrew) |
|---|---|---|---|---|---|---|
| required | `sane-utils libtiff-tools` | `sane-backends libtiff-tools` | `sane libtiff` | `sane-backends tiff` | `bash sane-utils tiff-tools` | `bash sane-backends libtiff` |
| OCR | `ocrmypdf` | `ocrmypdf` | `ocrmypdf tesseract-data-eng` | `python3-ocrmypdf` | `ocrmypdf` | `ocrmypdf` |

Don't remember any of this; `docscan --doctor` tells you. Linux is the main target; macOS is best effort (tested in CI, non-blocking). Network scanners without a dedicated
driver usually work through [sane-airscan](https://github.com/alexpevzner/sane-airscan).

## Usage

```bash
docscan                    # find the scanner and go
docscan --demo             # simulated scanner, no hardware needed
docscan -s adf --ocr       # feed a whole stack, make it searchable
docscan -m Gray -r 150 -o ~/Paperwork
docscan --doctor           # what's missing, which scanners are visible
```

| Key | Action |
|---|---|
| <kbd>Enter</kbd> | scan (or press the focused button) |
| <kbd>u</kbd> | undo the last page |
| <kbd>w</kbd> / <kbd>k</kbd> | save the PDF |
| <kbd>m</kbd> <kbd>d</kbd> <kbd>f</kbd> | next mode / resolution / source (Shift = previous) |
| <kbd>o</kbd> | toggle OCR |
| <kbd>q</kbd> / <kbd>Esc</kbd> | quit, or stop the current scan |

All options are in `docscan --help` and `man docscan`. Defaults can also come from environment
variables (`DOCSCAN_DEVICE`, `DOCSCAN_MODE`, `DOCSCAN_DPI`, `DOCSCAN_SOURCE`, `DOCSCAN_OUTPUT_DIR`,
`DOCSCAN_JPEG_QUALITY`, `DOCSCAN_OCR=1`, `DOCSCAN_OCR_LANG`, `DOCSCAN_LANG`).

## How it works

```
scanimage -L / -A  ──▶  device + capabilities (modes, dpi, sources)
scanimage -p ...   ──▶  TIFF per page, progress parsed live from stderr
tiffcp + tiff2pdf  ──▶  one PDF (JPEG-compressed, or lossless)  [img2pdf / ImageMagick fallback]
ocrmypdf           ──▶  invisible text layer (optional)
```

The UI is plain bash: an off-screen frame buffer flushed in one `printf`, SGR mouse reporting
(`\e[?1006h`), hit-testing for clickable areas, and long jobs in background subshells so the
animation never freezes. The `--demo` scanner even writes real TIFF files, in pure bash.

## Development

```bash
make lint        # shellcheck
make test        # bats unit tests + end-to-end test of the real TUI in a pseudo-terminal
make matrix      # the whole suite in Ubuntu, Debian, Fedora, Arch, openSUSE and Alpine containers
make screenshots # regenerate docs/*.svg from a live demo session
```

The end-to-end test drives `docscan --demo` through [`tools/tui_driver.py`](tools/tui_driver.py),
a tiny dependency-free terminal emulator. It's also what renders the screenshots above.

## License

[MIT](LICENSE) © Jan Lis
