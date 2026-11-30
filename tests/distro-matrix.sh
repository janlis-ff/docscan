#!/usr/bin/env bash
# Run the whole test suite inside fresh containers of several Linux distributions.
# Dependencies are installed with the command docscan itself suggests (`--deps-command`),
# so this also proves the per-distro package names are right.
#
#   tests/distro-matrix.sh                    all distros, in parallel
#   tests/distro-matrix.sh fedora:latest      just one
set -uo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
ENGINE=${ENGINE:-$(command -v docker || command -v podman)}
[[ -n $ENGINE ]] || { echo "need docker or podman" >&2; exit 2; }

DEFAULT_IMAGES=(ubuntu:24.04 debian:stable fedora:latest archlinux:latest opensuse/tumbleweed alpine:latest)
(($#)) && IMAGES=("$@") || IMAGES=("${DEFAULT_IMAGES[@]}")

# shellcheck disable=SC2016  # expanded inside the container
INNER='
set -e
if command -v apt-get >/dev/null; then
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -qq && apt-get install -y -qq bash bats python3 poppler-utils >/dev/null
elif command -v dnf >/dev/null; then dnf install -y -q bash bats python3 poppler-utils >/dev/null
elif command -v pacman >/dev/null; then pacman -Sy --noconfirm --needed bash bats python poppler >/dev/null
elif command -v zypper >/dev/null; then zypper -n -q install bash bats python3 poppler-tools >/dev/null
elif command -v apk >/dev/null; then apk add -q bash bats python3 poppler-utils
fi
cmd=$(bash /src/docscan --deps-command | sed "s/^sudo //")
echo "+ $cmd"
eval "$cmd" >/dev/null
bash /src/docscan --doctor
bats /src/tests/docscan.bats
bash /src/tests/e2e.sh
bash /src/tests/e2e.sh   # (twice: catches leftovers from a previous run)
'

LOGDIR=$(mktemp -d "${TMPDIR:-/tmp}/docscan-matrix.XXXXXX")
run_one() {
    local img=$1 log="$LOGDIR/${1//[\/:]/_}.log"
    if "$ENGINE" run --rm -v "$ROOT:/src:ro" -e LANG=C.UTF-8 "$img" sh -c "$INNER" > "$log" 2>&1; then
        printf '  \e[32m✓\e[0m %-22s\n' "$img"
    else
        printf '  \e[31m✗\e[0m %-22s (log: %s)\n' "$img" "$log"; tail -n 25 "$log" | sed 's/^/      /'
        return 1
    fi
}

echo "docscan distro matrix (${#IMAGES[@]} images, logs in $LOGDIR)"
pids=() fail=0
for img in "${IMAGES[@]}"; do run_one "$img" & pids+=($!); done
for p in "${pids[@]}"; do wait "$p" || fail=1; done
exit $fail
