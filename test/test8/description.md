# Test8: Isolated assertion-based regression suite

This supplements the seven existing shell/fixture tests; it does not replace
or change them. The existing `test/runtest.sh` discovers `test8/cmd.sh` in the
same way as the other test directories.

## Run

From the repository root:

```sh
./test/test8/cmd.sh                  # all 51 cases
./test/test8/cmd.sh --list           # case names
./test/test8/cmd.sh multi_buffers repeated_single highlight_cleanup
VIM_BIN=/path/to/vim ./test/test8/cmd.sh
NR_KEEP_TMP=1 ./test/test8/cmd.sh visual_block
(cd test && ./runtest.sh)            # old and new tests together
```

Requires a full Vim 8.2+ build with expression evaluation, window, syntax and
other normal Vim features, a POSIX shell and `mktemp`. On systems with the
`timeout` utility, each case has a 30-second limit (override with
`NR_TIMEOUT=60s`). No test framework or network access is required.

Each test starts in a separate temporary directory, invokes a fresh Vim
with `-u NONE -i NONE -n -es`, sources the plugin from this checkout, and
creates its own fixtures. A test must both return zero and write an explicit
PASS marker. Vim assertions, exceptions, premature quits and timeouts are
reported as failures. The runner continues after failures and exits nonzero
if any case fails. Failed cases print their assertion errors and a tail of
the Vim log. `NR_KEEP_TMP=1` preserves all fixtures and logs for debugging.

## Coverage

| Area | Cases | What is checked |
| --- | --- | --- |
| Linewise selection | 11 | Middle/first/last/whole/single-line ranges, insertion, deletion, blank lines, an empty line, Unicode, literal special characters |
| Write-back and lifecycle | 8 | `NR!`, repeated writes, buffer switching, `wq`, `WR`, `WR!`, discarding and disk-vs-buffer writes |
| Configuration and state | 8 | Highlight cleanup (including unrelated matches), no-highlight setting, protection and read-only buffers, vertical splits, status, synchronization toggles |
| Visual and navigation | 7 | Linewise, characterwise, multiline and block selections, visual mapping, `NRL`, `NW` |
| Multi-region | 14 | Single-line and ranged start markers, merging adjacent ranges, disjoint ranges, resizing, repeated writes, emptied regions, multiple source buffers, unprepare, reset, no selection, source order of many regions |
| Independent/diff windows | 3 | Range adjustment when two regions are open, merge conflict views, unified diff views |

## Adding cases

1. Add the name to `cases` in `cmd.sh`.
2. Define `s:Test_<name>()` in `suite.vim` (or add a data entry to
   `s:line_cases` for ordinary linewise replacements).
3. Create files with `s:Open()` and assert complete original-buffer contents,
   not only the changed line. Prefer public plugin commands and Vim's native
   `assert_*()` functions. Do not rely on fixed buffer numbers.
4. Run the new case on its own and then the full suite.

The tests assert intended behavior, including experimental multi-region and
less common diff/visual cases. A failure there may expose a previously
untested plugin bug; investigate the assertion rather than weakening it to
match actual output.
