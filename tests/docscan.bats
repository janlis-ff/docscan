#!/usr/bin/env bats
# Unit tests: source docscan (main does not run when sourced) and exercise its functions.

setup() {
    ROOT="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
    FIX="$BATS_TEST_DIRNAME/fixtures"
    # shellcheck source=../docscan
    source "$ROOT/docscan"
    set +u   # docscan enables nounset; bats itself is not nounset-clean
    export LC_ALL=C.UTF-8
    i18n_load en
}

# ---------------------------------------------------------------- CLI ----
@test "--version prints the version" {
    run bash "$ROOT/docscan" --version
    [ "$status" -eq 0 ]
    [[ $output == "docscan $DOCSCAN_VERSION" ]]
}

@test "--help documents every option" {
    run bash "$ROOT/docscan" --help
    [ "$status" -eq 0 ]
    for o in --device --mode --resolution --source --output-dir --jpeg-quality --ocr --ocr-lang --lang --demo --list --doctor; do
        [[ $output == *"$o"* ]]
    done
}

@test "unknown options are rejected" {
    run bash "$ROOT/docscan" --bogus
    [ "$status" -eq 2 ]
    [[ $output == *"unknown option"* ]]
}

@test "invalid jpeg quality is rejected" {
    run bash "$ROOT/docscan" --jpeg-quality 300
    [ "$status" -eq 2 ]
}

@test "--opt=value form is accepted" {
    run bash "$ROOT/docscan" --jpeg-quality=500
    [ "$status" -eq 2 ]
    [[ $output == *"jpeg-quality"* ]]
}

@test "refuses to start without a terminal" {
    run bash "$ROOT/docscan" --demo < /dev/null
    [ "$status" -eq 1 ]
    [[ $output == *"interactive terminal"* ]]
}

# ------------------------------------------------------------ helpers ----
@test "fmt_size" {
    fmt_size 1;        [ "$REPLY" = "1 kB" ]
    fmt_size 2048;     [ "$REPLY" = "2 kB" ]
    fmt_size 1572864;  [ "$REPLY" = "1.5 MB" ]
}

@test "fmt_time" {
    fmt_time 0;          [ "$REPLY" = "0:00" ]
    fmt_time 75000000;   [ "$REPLY" = "1:15" ]
}

@test "trunc and trunc_left count characters, not bytes" {
    trunc "Zażółć gęślą jaźń" 6;      [ "$REPLY" = "Zażół…" ]
    trunc_left "/home/user/Dokumenty/skan.pdf" 10; [ "$REPLY" = "…/skan.pdf" ]
}

@test "file_size is portable" {
    printf '12345' > "$BATS_TEST_TMPDIR/f"
    file_size "$BATS_TEST_TMPDIR/f"; [ "$REPLY" -eq 5 ]
}

# --------------------------------------------------------------- i18n ----
@test "English plurals" {
    plural 1; [ "$REPLY" = page ]
    plural 2; [ "$REPLY" = pages ]
}

@test "Polish plurals" {
    i18n_load pl_PL.UTF-8
    plural 1;  [ "$REPLY" = strona ]
    plural 3;  [ "$REPLY" = strony ]
    plural 5;  [ "$REPLY" = stron ]
    plural 12; [ "$REPLY" = stron ]
    plural 22; [ "$REPLY" = strony ]
}

@test "language follows the locale" {
    LANG=pl_PL.UTF-8 LC_ALL= LC_MESSAGES= DOCSCAN_LANG= i18n_load; [ "$UI_LANG" = pl ]
    LANG=de_DE.UTF-8 LC_ALL= LC_MESSAGES= DOCSCAN_LANG= i18n_load; [ "$UI_LANG" = en ]
}

@test "every Polish string has an English original" {
    i18n_load en; local -A en=(); for k in "${!T[@]}"; do en[$k]=1; done
    local n_en=${#T[@]}
    i18n_load pl
    [ "${#T[@]}" -eq "$n_en" ]          # Polish only overrides, never adds keys
}

@test "format placeholders match between languages" {
    i18n_load en; local -A en=(); for k in "${!T[@]}"; do en[$k]=${T[$k]}; done
    i18n_load pl
    for k in "${!T[@]}"; do
        a=$(grep -o '%[sd]' <<< "${en[$k]}" | tr -d '\n' || true); b=$(grep -o '%[sd]' <<< "${T[$k]}" | tr -d '\n' || true)
        [ "$a" = "$b" ] || { echo "placeholder mismatch in $k: '$a' vs '$b'"; return 1; }
    done
}

@test "mode and source labels" {
    mode_label Color;           [ "$REPLY" = Color ]
    mode_label "24bit Color";   [ "$REPLY" = Color ]
    mode_label "True Gray";     [ "$REPLY" = Grayscale ]
    mode_label Lineart;         [ "$REPLY" = "Black & white" ]
    mode_label "Black & White"; [ "$REPLY" = "Black & white" ]
    source_label Flatbed;       [ "$REPLY" = Flatbed ]
    source_label "ADF Duplex";  [ "$REPLY" = "Feeder, duplex" ]
    source_label "Automatic Document Feeder"; [ "$REPLY" = Feeder ]
}

# ---------------------------------------------------- option parsing ----
@test "parses a real Canon LiDE 110 (genesys)" {
    parse_options "$FIX/genesys-lide110.txt"
    [ "${MODES[*]}" = "Color Gray" ]
    [ "${DPIS[*]}" = "75 100 150 300 600 1200" ]
    [ "${SOURCES[*]}" = "Flatbed" ]
    [ "$HAS_DEPTH" = 1 ]
}

@test "parses an eSCL/airscan device with a feeder" {
    parse_options "$FIX/airscan-adf.txt"
    [ "${MODES[*]}" = "Color Gray Lineart" ]
    [ "${#SOURCES[@]}" -eq 3 ]
    [ "${SOURCES[2]}" = "ADF Duplex" ]
    [ "$SRC_DEFAULT" = Flatbed ]
    [ "$HAS_DEPTH" = 0 ]
}

@test "parses resolution ranges and modes with spaces" {
    parse_options "$FIX/range-modes.txt"
    [ "${#MODES[@]}" -eq 3 ]
    [ "${MODES[2]}" = "Black & White" ]
    [ "${DPIS[*]}" = "75 100 150 200 300 400 600" ]
    [ "$SRC_DEFAULT" = "ADF Front" ]
}

@test "falls back to sane defaults for odd devices" {
    parse_options "$FIX/minimal.txt"
    [ "${MODES[*]}" = "Color Gray" ]
    [ "${DPIS[*]}" = "150 300 600" ]
    [ "${#SOURCES[@]}" -eq 0 ]
}

@test "pick_mode prefers the requested mode, then colour" {
    pick_mode gray Color Gray;                          [ "$REPLY" = Gray ]
    pick_mode "" "Black & White" "True Gray" "24bit Color"; [ "$REPLY" = "24bit Color" ]
    pick_mode nonsense Lineart Gray;                    [ "$REPLY" = Lineart ]
}

@test "pick_source understands 'adf'" {
    pick_source adf Flatbed Flatbed ADF "ADF Duplex"; [ "$REPLY" = ADF ]
    pick_source "" Flatbed Flatbed ADF;               [ "$REPLY" = Flatbed ]
    pick_source "adf duplex" Flatbed Flatbed ADF "ADF Duplex"; [ "$REPLY" = "ADF Duplex" ]
}

@test "nearest_dpi" {
    nearest_dpi 300 75 150 300 600; [ "$REPLY" = 300 ]
    nearest_dpi 250 75 150 200 600; [ "$REPLY" = 200 ]
    nearest_dpi 9000 75 150;        [ "$REPLY" = 150 ]
}

@test "is_adf / is_bw_mode" {
    is_adf "ADF Front"; is_adf "Automatic Document Feeder"; ! is_adf Flatbed
    is_bw_mode Lineart; is_bw_mode "Black & White"; ! is_bw_mode Gray
}

@test "device detection skips webcams" {
    parse_devices "$FIX/devices.txt"
    [ "$DEV" = "genesys:libusb:001:007" ]
    [ "$DEV_NAME" = "Canon LiDE 110" ]
}

@test "device can be forced" {
    parse_devices "$FIX/devices.txt" "airscan:e0:Brother MFC-L2710DW"
    [[ $DEV_NAME == "eSCL Brother MFC-L2710DW"* ]]
}

# ------------------------------------------------------ distro support ----
@test "dependency commands per package manager" {
    OS_PM=apt;    deps_command base; [ "$REPLY" = "sudo apt-get install -y sane-utils libtiff-tools" ]
    OS_PM=dnf;    deps_command base; [ "$REPLY" = "sudo dnf install -y sane-backends libtiff-tools" ]
    OS_PM=pacman; deps_command all;  [[ $REPLY == "sudo pacman -S --needed --noconfirm sane libtiff ocrmypdf"* ]]
    OS_PM=brew;   deps_command ocr;  [ "$REPLY" = "brew install ocrmypdf" ]
    OS_PM=nope;   deps_command base; [ -z "$REPLY" ]
}

@test "Polish users get the Polish OCR language pack" {
    i18n_load pl
    OS_PM=apt; deps_packages ocr; [[ $REPLY == *tesseract-ocr-pol* ]]
}

@test "--deps-command works on this system" {
    run bash "$ROOT/docscan" --deps-command
    [ "$status" -eq 0 ] || skip "unknown package manager here"
    [[ $output == *install* || $output == *"apk add"* || $output == *"pacman -S"* ]]
}

# ---------------------------------------------------------- PDF build ----
@test "demo_tiff writes a valid TIFF" {
    demo_tiff "$BATS_TEST_TMPDIR/p.tif" 200 280 50
    file_size "$BATS_TEST_TMPDIR/p.tif"; [ "$REPLY" -eq $((174 + 200*280)) ]
    [ "$(head -c 4 "$BATS_TEST_TMPDIR/p.tif" | od -An -c | tr -d ' ')" = 'II*\0' ]
}

@test "build_pdf makes a multi-page PDF" {
    pdf_backend; [ -n "$REPLY" ] || skip "no PDF backend installed"
    demo_tiff "$BATS_TEST_TMPDIR/a.tif" 200 280 50
    demo_tiff "$BATS_TEST_TMPDIR/b.tif" 200 280 50
    mkdir "$BATS_TEST_TMPDIR/out"
    build_pdf "$BATS_TEST_TMPDIR/out/x.pdf" 85 0 "$BATS_TEST_TMPDIR/a.tif" "$BATS_TEST_TMPDIR/b.tif"
    [ "$(head -c 5 "$BATS_TEST_TMPDIR/out/x.pdf")" = "%PDF-" ]
    [ "$(grep -ac '/Type */Page[^s]' "$BATS_TEST_TMPDIR/out/x.pdf")" -ge 2 ]
}

@test "build_pdf lossless mode" {
    pdf_backend; [ -n "$REPLY" ] || skip "no PDF backend installed"
    demo_tiff "$BATS_TEST_TMPDIR/a.tif" 200 280 50
    mkdir "$BATS_TEST_TMPDIR/out"
    build_pdf "$BATS_TEST_TMPDIR/out/x.pdf" 0 1 "$BATS_TEST_TMPDIR/a.tif"
    [ "$(head -c 5 "$BATS_TEST_TMPDIR/out/x.pdf")" = "%PDF-" ]
}

@test "documents_dir reads user-dirs.dirs without xdg-user-dir" {
    export HOME="$BATS_TEST_TMPDIR/home" XDG_CONFIG_HOME="$BATS_TEST_TMPDIR/home/.config"
    mkdir -p "$HOME/Dokumenty" "$XDG_CONFIG_HOME"
    echo 'XDG_DOCUMENTS_DIR="$HOME/Dokumenty"' > "$XDG_CONFIG_HOME/user-dirs.dirs"
    have() { [[ $1 != xdg-user-dir ]] && command -v "$1" >/dev/null; }
    documents_dir; [ "$REPLY" = "$HOME/Dokumenty" ]
}
