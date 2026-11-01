#!/usr/bin/env bash
# Run one command (a reproducer, a fuzz loop, a test run) with a memory cap and a timeout,
# so a runaway allocation is killed on its own instead of taking the session down with it.
#
# Usage: run-capped.sh [-m MEM] [-t SECONDS] command [args...]
#   -m  memory cap, systemd syntax (512M, 4G); default 4G
#   -t  wall-clock timeout in seconds; default 120
#
# Exit status is the command's, or 124 on timeout, or 137 (SIGKILL) when the memory cap was hit.
#
# Mechanisms, strongest available first:
#   1. Linux with a systemd user manager: a transient scope with MemoryMax. An OOM inside the
#      scope kills only the scope; without one, the kernel OOM killer may pick the terminal's
#      whole scope, agent session included.
#   2. ASan builds anywhere: ASAN_OPTIONS hard_rss_limit_mb, added unless already set.
#   3. Otherwise, for non-ASan binaries: ulimit -v. (ASan reserves terabytes of virtual address
#      space for its shadow memory, so ulimit -v makes ASan binaries fail at startup; they rely on 2.)
set -u
MEM=4G
SECS=120
while getopts "m:t:" opt; do
    case $opt in
        m) MEM=$OPTARG ;;
        t) SECS=$OPTARG ;;
        *) echo "usage: ${BASH_SOURCE[0]} [-m MEM] [-t SECONDS] command [args...]" >&2; exit 2 ;;
    esac
done
shift $((OPTIND - 1))
[ $# -gt 0 ] || { echo "run-capped.sh: no command given" >&2; exit 2; }

to_mb() {  # 512M / 4G / 4096 -> megabytes
    local v=${1%[bB]}
    case $v in
        *[gG]) echo $(( ${v%?} * 1024 )) ;;
        *[mM]) echo "${v%?}" ;;
        *[kK]) echo $(( ${v%?} / 1024 )) ;;
        *) echo $(( v / 1048576 )) ;;
    esac
}
MB=$(to_mb "$MEM")

case ${ASAN_OPTIONS:-} in
    *hard_rss_limit_mb*) ;;
    *) export ASAN_OPTIONS="${ASAN_OPTIONS:+$ASAN_OPTIONS:}hard_rss_limit_mb=$MB" ;;
esac
case ${ASAN_OPTIONS} in
    *detect_leaks*) ;;
    *) export ASAN_OPTIONS="$ASAN_OPTIONS:detect_leaks=0" ;;
esac

TIMEOUT=$(command -v timeout || command -v gtimeout || true)
if [ -n "$TIMEOUT" ]; then
    TIMED=("$TIMEOUT" -k 5 "$SECS")
else
    echo "run-capped.sh: no timeout(1) found (on macOS: brew install coreutils); running without one" >&2
    TIMED=()
fi

if command -v systemd-run >/dev/null 2>&1 && systemd-run --user --scope -q true >/dev/null 2>&1; then
    exec systemd-run --user --scope -q -p MemoryMax="$MEM" -p MemorySwapMax=0 -p OOMPolicy=kill \
        -- ${TIMED[@]+"${TIMED[@]}"} "$@"
fi

exe=$(command -v "$1" || echo "$1")
if [ -f "$exe" ] && grep -q __asan_init "$exe" 2>/dev/null; then
    exec ${TIMED[@]+"${TIMED[@]}"} "$@"          # ASan: hard_rss_limit_mb above is the cap
fi
ulimit -v $(( MB * 1024 )) 2>/dev/null ||
    echo "run-capped.sh: could not set ulimit -v; running without a memory cap" >&2
exec ${TIMED[@]+"${TIMED[@]}"} "$@"
