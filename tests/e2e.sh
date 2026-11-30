#!/usr/bin/env bash
# End-to-end test: drives `docscan --demo` in a pseudo-terminal (no scanner needed),
# scans one flatbed page + a 3-page feeder batch, saves the PDF and checks it.
#
#   tests/e2e.sh            run the test
#   tests/e2e.sh --text     also print every captured screen
#   SVG_DIR=docs tests/e2e.sh   also write README screenshots
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
TMP=$(mktemp -d "${TMPDIR:-/tmp}/docscan-e2e.XXXXXX")
trap 'rm -rf "$TMP"' EXIT
PDF="$TMP/out/demo.pdf"
LANG_UI=${E2E_LANG:-en}
if [[ $LANG_UI == pl ]]; then CONFIRM_MARK="Zapisać PDF?" SAVED_MARK="✓ Zapisano"
else CONFIRM_MARK="Save PDF?" SAVED_MARK="✓ Saved"; fi

cat > "$TMP/script.json" <<EOF
{
  "cmd": ["bash", "$ROOT/docscan", "--demo", "--lang", "$LANG_UI"],
  "cols": 80, "rows": 32,
  "env": {"HOME": "$TMP", "LANG": "C.UTF-8"},
  "unset": ["DISPLAY", "WAYLAND_DISPLAY", "LC_ALL", "DOCSCAN_LANG"],
  "steps": [
    {"until": "▶", "timeout": 30}, {"wait": 0.5}, {"snap": "idle", "svg": "screen-idle.svg"},
    {"keys": "\r", "after": 2.2}, {"snap": "scanning", "svg": "screen-scanning.svg"},
    {"until": "▶", "timeout": 40}, {"wait": 0.3}, {"snap": "page1"},
    {"keys": "f", "after": 0.5}, {"snap": "adf"},
    {"keys": "\r", "after": 1.5}, {"until": "▶", "timeout": 90}, {"wait": 0.3},
    {"snap": "batch", "svg": "screen-pages.svg"},
    {"keys": "w", "after": 0.5}, {"until": "╭─", "timeout": 10}, {"wait": 0.3}, {"snap": "path"},
    {"keys": "\u0015$PDF\r", "after": 0.5}, {"until": "$CONFIRM_MARK", "timeout": 10}, {"wait": 0.3}, {"snap": "confirm"},
    {"keys": "\r", "after": 0.5}, {"until": "$SAVED_MARK", "timeout": 60}, {"wait": 0.3},
    {"snap": "saved", "svg": "screen-saved.svg"},
    {"keys": "\u001b", "after": 0.5}
  ]
}
EOF

SNAPS_JSON="$TMP/snaps.json" python3 "$ROOT/tools/tui_driver.py" "$TMP/script.json" \
    ${SVG_DIR:+--svg-dir "$SVG_DIR"} "$@" || { echo "FAIL: docscan did not exit cleanly"; exit 1; }

fail=0
expect() {   # snap pattern description
    if python3 -c 'import json,sys; s=json.load(open(sys.argv[1]))["snaps"][sys.argv[2]]; sys.exit(0 if sys.argv[3] in s else 1)' \
        "$TMP/snaps.json" "$1" "$2"; then
        echo "  ok    $3"
    else
        echo "  FAIL  $3 (screen '$1' lacks: $2)"; fail=1
    fi
}

echo "docscan e2e ($LANG_UI)"
if [[ $LANG_UI == pl ]]; then
    expect idle     "D O C S C A N"            "title is drawn"
    expect idle     "Skaner demo"              "demo scanner detected"
    expect page1    "Strona 1 gotowa"          "flatbed page scanned"
    expect batch    "Dodano 3 strony z podajnika" "feeder batch added 3 pages"
    expect saved    "Zapisano"                 "save confirmation shown"
else
    expect idle     "D O C S C A N"            "title is drawn"
    expect idle     "Demo scanner"             "demo scanner detected"
    expect scanning "Page 1"                   "progress line while scanning"
    expect page1    "Page 1 ready"             "flatbed page scanned"
    expect adf      "Feeder"                   "source switched to the feeder"
    expect batch    "Added 3 pages from the feeder" "feeder batch added 3 pages"
    expect batch    "Pages: 4"                 "page counter"
    expect path     "Where to save the PDF?"   "path dialog"
    expect confirm  "Save PDF?"                "confirmation dialog"
    expect saved    "Saved"                    "save confirmation shown"
fi

if [[ -s $PDF ]] && head -c 5 "$PDF" | grep -q '%PDF-'; then
    echo "  ok    PDF written ($(wc -c < "$PDF") bytes)"
    if command -v pdfinfo >/dev/null; then
        pages=$(pdfinfo "$PDF" | sed -n 's/^Pages: *//p')
        if [[ $pages == 4 ]]; then echo "  ok    PDF has 4 pages"; else echo "  FAIL  PDF has $pages pages, expected 4"; fail=1; fi
    fi
else
    echo "  FAIL  no PDF at $PDF"; fail=1
fi
exit $fail
