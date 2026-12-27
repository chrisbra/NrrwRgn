#!/bin/sh
# Run one isolated Vim process per test case.
set -u

here=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P) || exit 1
root=$(CDPATH= cd -- "$here/../.." && pwd -P) || exit 1
vim_bin=${VIM_BIN:-vim}

cases='line_middle line_first line_last line_whole line_single line_grow line_shrink line_blank line_empty line_unicode line_literal
single_window repeated_split repeated_single write_and_close widen_command widen_close discard_changes disk_write_split
highlight_cleanup no_highlight protect_original readonly_original unprotected_original vertical_split status sync_toggle
visual_line visual_char visual_multiline visual_block visual_mapping last_region window_region
multi_single multi_adjacent multi_disjoint multi_resize multi_repeated_write multi_emptied_region multi_buffers multi_unprepare multi_reset multi_empty multi_order_2 multi_order_15 multi_order_22 multi_order_74
independent_regions merge_conflict unified_diff'

usage() {
    printf '%s\n' "Usage: $0 [--list | --help | CASE ...]" \
        'VIM_BIN selects the Vim executable (default: vim).' \
        'NR_KEEP_TMP=1 keeps temporary fixtures and diagnostics.' \
        'NR_TIMEOUT sets the optional per-case timeout (default: 30s).'
}

case "${1:-}" in
    --list) printf '%s\n' $cases; exit 0 ;;
    --help|-h) usage; exit 0 ;;
esac

if [ "$#" -eq 0 ]; then
    # Intentional word splitting: case names contain no whitespace.
    set -- $cases
fi
for name do
    # Reject unknown names, including shell metacharacters and path traversal.
    found=0
    for known in $cases; do
        if [ "$name" = "$known" ]; then found=1; break; fi
    done
    if [ "$found" -ne 1 ]; then
        printf 'Unknown test: %s\n' "$name" >&2
        exit 2
    fi
done

if ! command -v "$vim_bin" >/dev/null 2>&1; then
    printf 'Vim executable not found: %s\n' "$vim_bin" >&2
    exit 2
fi
# Resolve a relative executable path before changing into the fixture directory.
case "$vim_bin" in
    */*) vim_bin=$(CDPATH= cd -- "$(dirname -- "$vim_bin")" && pwd -P)/$(basename -- "$vim_bin") ;;
esac
if ! "$vim_bin" --version | grep -q '+eval'; then
    printf 'A full Vim build with +eval is required (VIM_BIN=%s).\n' "$vim_bin" >&2
    exit 2
fi
if [ ! -f "$root/plugin/NrrwRgn.vim" ] || [ ! -f "$root/autoload/nrrwrgn.vim" ]; then
    printf 'Plugin source not found under %s\n' "$root" >&2
    exit 2
fi

work=$(mktemp -d "${TMPDIR:-/tmp}/nrrwrgn-tests.XXXXXXXX") || exit 1
work=$(CDPATH= cd -- "$work" && pwd -P) || exit 1
cleanup() {
    if [ "${NR_KEEP_TMP:-0}" = 1 ]; then
        printf 'Temporary files: %s\n' "$work"
    else
        rm -rf -- "$work"
    fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP

passed=0
failed=0
index=0
for name do
    index=$((index + 1))
    case_dir="$work/$index-$name"
    mkdir -- "$case_dir" || exit 1
    # A completion marker prevents a premature :q/:wq from being a false pass.
    if (
        cd "$case_dir" || exit 1
        export LC_ALL=C NR_ROOT="$root" NR_CASE="$name"
        export NR_RESULT="$case_dir/result.txt"
        if [ "$name" = window_region ]; then
            export TERM=xterm
            export NR_VIM_BIN="$vim_bin"
            export NR_SUITE="$here/suite.vim"
            export NR_LOG="$case_dir/vim.log"

            set -- script -q -e -c \
                'exec "$NR_VIM_BIN" -N -u NONE -i NONE -n --cmd "set encoding=utf-8" -V1"$NR_LOG" -S "$NR_SUITE"' \
                /dev/null
        else
            set -- "$vim_bin" -N -u NONE -i NONE -n -es \
                --cmd 'set encoding=utf-8' \
                -V1"$case_dir/vim.log" -S "$here/suite.vim"
        fi

        if command -v timeout >/dev/null 2>&1; then
            timeout -k 2s "${NR_TIMEOUT:-30s}" "$@" </dev/null
        else
            "$@" </dev/null
        fi
    ) >"$case_dir/output.log" 2>&1 &&
        [ -f "$case_dir/result.txt" ] &&
        [ "$(cat "$case_dir/result.txt")" = PASS ]; then
        printf '  PASS %s\n' "$name"
        passed=$((passed + 1))
    else
        printf '  FAIL %s\n' "$name"
        if [ -f "$case_dir/result.txt" ]; then
            sed 's/^/    /' "$case_dir/result.txt"
        else
            printf '%s\n' '    Vim did not complete the test (error, timeout or premature exit).'
        fi
        if [ -s "$case_dir/output.log" ]; then
            sed 's/^/    /' "$case_dir/output.log"
        fi
        if [ -s "$case_dir/vim.log" ]; then
            printf '%s\n' '    --- Vim log (last 30 lines) ---'
            tail -n 30 "$case_dir/vim.log" | sed 's/^/    /'
        fi
        failed=$((failed + 1))
    fi
done
printf 'NrrwRgn: %d passed, %d failed (%d total)\n' "$passed" "$failed" "$((passed + failed))"
[ "$failed" -eq 0 ]
