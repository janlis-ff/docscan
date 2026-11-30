# Changelog

## 1.0.0 — 2026-11-30

First public release. Grew out of a personal `skanuj.sh` script.

- Animated terminal UI: scanner glass with a moving light bar, live progress with ETA, mouse support
- Automatic document feeder (ADF/duplex): scan a whole stack in one go
- Searchable PDFs with OCR (ocrmypdf), languages picked from what tesseract has installed
- English and Polish interface, chosen from the locale
- `--demo` mode with a simulated scanner, no hardware needed
- `--doctor`: dependency, terminal and scanner check with the right install command per distro
- PDF backends: libtiff (tiffcp + tiff2pdf), img2pdf or ImageMagick, whichever is installed
- Installer, Makefile, man page, bash and zsh completion, AUR PKGBUILD
- Tested on Ubuntu, Debian, Fedora, Arch, openSUSE and Alpine in CI
