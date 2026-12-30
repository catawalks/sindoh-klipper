#!/bin/sh
# Run all touch screen tests for all boards, in parallel, on a PC (Linux or
# WSL with python3 and Pillow). Nothing is sent to a printer: testkit.py
# plays Moonraker. One line per test and board; exit code 1 on a failure.
#
#   sh run_tests.sh [-v] [-b "BOARD ..."] [TEST ...]
#     -v      also list the checks skipped on each board, by name
#     -b      only these boards (DP200 DP201 1X_r1 TOC H_r1)
#     TEST    only the tests with this in their file name, e.g. "wifi"
#   JOBS=N    how many at once (default: the number of processors)
cd "$(dirname "$0")" || exit 2

if [ "$1" = --one ]; then       # (called by xargs below) output folder, test, board
    out=$2/$3.$4
    s=$(date +%s)
    # the time limit is far above what a test takes: for one that hangs
    if [ "$4" = any ]; then
        timeout 170 python3 "$3" > "$out" 2>&1
    else
        timeout 170 python3 "$3" --board "$4" > "$out" 2>&1
    fi
    echo "$? $(($(date +%s) - s))" > "$out.rc"
    exit 0                      # (a failure must not stop xargs)
fi

BOARDS='DP200 DP201 1X_r1 TOC H_r1'
VERBOSE=
while :; do
    case $1 in
        -v) VERBOSE=1; shift;;
        -b) BOARDS=${2:?names of boards expected}; shift 2;;
        -*) sed -n '2,11s/^# \{0,1\}//p' "$0"; exit 2;;
        *) break;;
    esac
done

python3 -c 'import PIL' 2>/dev/null || { echo "run_tests: python3 with Pillow is needed"; exit 2; }
OUT=$(mktemp -d) || exit 2
trap 'rm -rf "$OUT"' EXIT
trap 'exit 2' INT TERM
export TMPDIR="$OUT"      # so a test that is killed leaves nothing behind
export PYTHONPYCACHEPREFIX="$OUT/pyc"      # the source tree stays clean
[ -n "$JOBS" ] || JOBS=$(nproc 2>/dev/null || echo 2)

for t in test_*.py check_text_fit.py; do
    if [ $# -gt 0 ]; then
        ok=
        for w in "$@"; do
            case $t in *"$w"*) ok=1;; esac
        done
        [ "$ok" ] || continue
    fi
    case $t in
        test_dp200_wifi_watchdog.py) echo "$t any";;      # no screen, no board
        *) for b in $BOARDS; do echo "$t $b"; done;;
    esac
done > "$OUT/list"
[ -s "$OUT/list" ] || { echo "run_tests: no such test"; exit 2; }

# the app compiled once, not by every test at the same time
python3 -c 'import sys; sys.path.insert(0, "."); import dp200_screen' > /dev/null 2>&1
xargs -n 2 -P "$JOBS" sh ./run_tests.sh --one "$OUT" < "$OUT/list"

bad=0 n=0
while read -r t b; do
    f=$OUT/$t.$b
    rc=no-result secs=0
    [ -f "$f.rc" ] && read -r rc secs < "$f.rc"
    n=$((n + 1))
    res=$(sed -n 's/^RESULT [^:]*: //p' "$f")
    # a test that ends early with exit code 0 would have no RESULT line
    if [ "$rc" = 0 ] && { [ "$res" ] || [ "$b" = any ]; }; then
        printf 'ok    %-30s %-6s %3ss  %s\n' "$t" "$b" "$secs" "$res"
        [ "$VERBOSE" ] && sed -n 's/^\(.*[^ ]\)  *SKIP (/        skipped: \1 (/p' "$f"
    else
        bad=$((bad + 1))
        printf 'FAIL  %-30s %-6s %3ss  %s (exit code %s)\n' "$t" "$b" "$secs" "$res" "$rc"
        grep ' FAIL' "$f" | sed 's/^/        /'
        # what a check found, or where the test itself broke
        grep -v -e ' ok$' -e ' SKIP (' -e ' FAIL' -e '^RESULT' -e '^[0-9][0-9]:[0-9][0-9]:' "$f" | tail -12 | sed 's/^/        | /'
    fi
done < "$OUT/list"
echo "$n runs, $bad failed"
[ "$bad" = 0 ]
