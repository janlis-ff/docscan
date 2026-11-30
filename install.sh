#!/usr/bin/env bash
# docscan installer.
#
#   From a clone:  ./install.sh [options]
#   One-liner:     curl -fsSL https://raw.githubusercontent.com/janlis-ff/docscan/main/install.sh | bash
#
# Options:
#   --prefix DIR   install under DIR (default: ~/.local, or /usr/local when run as root)
#   --deps         also install scanner/PDF dependencies with your package manager (asks first)
#   --ocr          with --deps: include OCR (ocrmypdf + tesseract)
#   -y, --yes      do not ask for confirmation
#   --uninstall    remove docscan from PREFIX
set -euo pipefail

REPO=${DOCSCAN_REPO:-janlis-ff/docscan}
REF=${DOCSCAN_REF:-main}
RAW="https://raw.githubusercontent.com/$REPO/$REF"
FILES=(docscan man/docscan.1 completions/docscan.bash completions/_docscan)

PREFIX="" DEPS=0 OCR=0 YES=0 UNINSTALL=0
while (($#)); do
    case $1 in
        --prefix)    PREFIX=${2:?--prefix needs a directory}; shift ;;
        --prefix=*)  PREFIX=${1#*=} ;;
        --deps)      DEPS=1 ;;
        --ocr)       OCR=1 ;;
        -y|--yes)    YES=1 ;;
        --uninstall) UNINSTALL=1 ;;
        -h|--help)   sed -n '2,14p' "$0" 2>/dev/null | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "install.sh: unknown option $1" >&2; exit 2 ;;
    esac
    shift
done
if [[ -z $PREFIX ]]; then
    if ((EUID == 0)); then PREFIX=/usr/local; else PREFIX="$HOME/.local"; fi
fi

c_ok=$'\e[32m' c_dim=$'\e[2m' c_b=$'\e[1m' c_r=$'\e[0m'
[[ -t 1 ]] || { c_ok="" c_dim="" c_b="" c_r=""; }
say() { printf '%s\n' "$*"; }
ask() {   # works even when the script itself is piped into bash
    ((YES)) && return 0
    local a
    if [[ -r /dev/tty ]]; then read -r -p "$1 [y/N] " a < /dev/tty; else return 1; fi
    [[ ${a,,} == y* ]]
}

BIN="$PREFIX/bin/docscan"
MAN="$PREFIX/share/man/man1/docscan.1"
BASHC="$PREFIX/share/bash-completion/completions/docscan"
ZSHC="$PREFIX/share/zsh/site-functions/_docscan"

if ((UNINSTALL)); then
    rm -f "$BIN" "$MAN" "$BASHC" "$ZSHC"
    say "${c_ok}✓${c_r} docscan removed from $PREFIX"
    exit 0
fi

# Use files next to this script when run from a clone, otherwise download them.
SRC=""
if [[ -n ${BASH_SOURCE[0]:-} && -f "$(dirname "${BASH_SOURCE[0]}")/docscan" ]]; then
    SRC=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
else
    command -v curl >/dev/null || command -v wget >/dev/null || { echo "need curl or wget" >&2; exit 1; }
    SRC=$(mktemp -d "${TMPDIR:-/tmp}/docscan-install.XXXXXX")
    trap 'rm -rf "$SRC"' EXIT
    say "${c_dim}Downloading docscan ($REPO@$REF)…${c_r}"
    for f in "${FILES[@]}"; do
        mkdir -p "$SRC/$(dirname "$f")"
        if command -v curl >/dev/null; then curl -fsSL "$RAW/$f" -o "$SRC/$f"
        else wget -qO "$SRC/$f" "$RAW/$f"; fi
    done
fi

install -d "$PREFIX/bin" "$(dirname "$MAN")" "$(dirname "$BASHC")" "$(dirname "$ZSHC")"
install -m 755 "$SRC/docscan" "$BIN"
install -m 644 "$SRC/man/docscan.1" "$MAN"
install -m 644 "$SRC/completions/docscan.bash" "$BASHC"
install -m 644 "$SRC/completions/_docscan" "$ZSHC"
say "${c_ok}✓${c_r} installed ${c_b}$("$BIN" --version)${c_r} → $BIN"

case ":$PATH:" in
    *":$PREFIX/bin:"*) ;;
    *) say "  ${c_b}Note:${c_r} $PREFIX/bin is not on your PATH. Add this to your shell profile:"
       say "    export PATH=\"$PREFIX/bin:\$PATH\"" ;;
esac

if ((DEPS)); then
    deps_flag=(); ((OCR)) && deps_flag=(--ocr)
    if cmd=$("$BIN" --deps-command "${deps_flag[@]}"); then
        say "Dependencies for your system: ${c_b}$cmd${c_r}"
        if ask "Run it now?"; then
            ((EUID == 0)) && cmd=${cmd#sudo }
            eval "$cmd"
        fi
    else
        say "Unknown package manager — install SANE (scanimage) and libtiff tools manually."
    fi
fi

say ""
"$BIN" --doctor || true
say "Try it without a scanner: ${c_b}docscan --demo${c_r}"
