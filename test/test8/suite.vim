" NrrwRgn regression tests. Run via cmd.sh; each case gets a new Vim process.
scriptencoding utf-8
if v:version < 802
    call writefile(["Vim 8.2 or newer is required"], $NR_RESULT)
    cquit
endif
set encoding=utf-8
set fileencodings=utf-8
set nocompatible nomore hidden noswapfile nobackup nowritebackup noundofile
set selection=inclusive shortmess+=I nofoldenable
set lines=40 columns=100

" No user plugins, vimrc, packages or viminfo. Keep Vim's own runtime available.
let &runtimepath = escape($NR_ROOT, ',') . ',' . escape($VIMRUNTIME, ',')
let &packpath = &runtimepath
let mapleader = ','

" Helpers -----------------------------------------------------------------
func! s:Open(name, lines) abort
    if writefile(a:lines, a:name) != 0
        throw 'Cannot create fixture: ' . a:name
    endif
    execute 'edit ' . fnameescape(a:name)
    setlocal commentstring=#\ %s
    return bufnr('%')
endfunc

func! s:Buffer(buf, expected, message) abort
    call assert_equal(a:expected, getbufline(a:buf, 1, '$'), a:message)
endfunc

func! s:Current(expected, message) abort
    call assert_equal(a:expected, getline(1, '$'), a:message)
endfunc

func! s:Narrow(first, last, bang) abort
    let original = bufnr('%')
    let selected = getline(a:first, a:last)
    execute a:first . ',' . a:last . 'NR' . a:bang
    call assert_notequal(original, bufnr('%'), 'NR must open a different buffer')
    call assert_equal('acwrite', &l:buftype, 'narrowed buffer type')
    call assert_false(buflisted(bufnr('%')), 'narrowed buffer is not listed')
    call s:Current(selected, 'initial narrowed content')
    return bufnr('%')
endfunc

func! s:Replace(lines) abort
    if empty(a:lines)
        throw 'Use [''''] to represent an empty Vim buffer'
    endif
    if setline(1, a:lines) != 0
        throw 'Cannot replace narrowed contents'
    endif
    if line('$') > len(a:lines)
        if deletebufline(bufnr('%'), len(a:lines) + 1, '$') != 0
            throw 'Cannot delete excess narrowed lines'
        endif
    endif
endfunc

func! s:Switch(buf) abort
    execute 'buffer ' . a:buf
    call assert_equal(a:buf, bufnr('%'), 'switched to intended buffer')
endfunc

func! s:Goto(win) abort
    if !win_gotoid(a:win)
        throw 'Window no longer exists: ' . a:win
    endif
endfunc

func! s:UniqueLine(text) abort
    let lnum = index(getline(1, '$'), a:text) + 1
    if lnum == 0 || count(getline(1, '$'), a:text) != 1
        throw 'Expected one narrowed line: ' . string(a:text)
    endif
    return lnum
endfunc

func! s:EditLine(old, new) abort
    call assert_equal(0, setline(s:UniqueLine(a:old), a:new))
endfunc

func! s:Markers() abort
    return filter(getline(1, '$'), 'v:val =~# " Start NrrwRgn\\d\\+ buffer:"')
endfunc

func! s:CheckMarkers(ranges) abort
    let markers = s:Markers()
    call assert_equal(len(a:ranges), len(markers), 'number of regions')
    for suffix in a:ranges
        call assert_equal(1, len(filter(copy(markers), 'stridx(v:val, suffix) >= 0')),
                    \ 'one start marker containing range ' . suffix)
    endfor
endfunc

func! s:DiffWindows() abort
    let contents = []
    for nr in range(1, winnr('$'))
        if getwinvar(nr, '&diff')
            call add(contents, getbufline(winbufnr(nr), 1, '$'))
        endif
    endfor
    return contents
endfunc

" Linewise selection: boundaries, edits, preservation of surrounding text. --
let s:line_cases = {
            \ 'line_middle': [['head', 'one', 'two', 'tail'], 2, 3,
            \                 ['ONE', 'TWO'], ['head', 'ONE', 'TWO', 'tail']],
            \ 'line_first':  [['one', 'two', 'tail'], 1, 2,
            \                 ['new'], ['new', 'tail']],
            \ 'line_last':   [['head', 'one', 'two'], 2, 3,
            \                 ['new', 'last', 'extra'], ['head', 'new', 'last', 'extra']],
            \ 'line_whole':  [['one', 'two'], 1, 2,
            \                 ['new'], ['new']],
            \ 'line_single': [['head', 'one', 'tail'], 2, 2,
            \                 ['ONE'], ['head', 'ONE', 'tail']],
            \ 'line_grow':   [['head', 'one', 'tail'], 2, 2,
            \                 ['one', 'two', 'three'], ['head', 'one', 'two', 'three', 'tail']],
            \ 'line_shrink': [['head', 'one', 'two', 'three', 'tail'], 2, 4,
            \                 ['two'], ['head', 'two', 'tail']],
            \ 'line_blank':  [['head', '', 'middle', '', 'tail'], 2, 4,
            \                 ['', 'changed', '', ''], ['head', '', 'changed', '', '', 'tail']],
            \ 'line_empty':  [[''], 1, 1, ['created'], ['created']],
            \ 'line_unicode': [['head', 'Grüße', '日本語', 'tail'], 2, 3,
            \                  ['café', '世界'], ['head', 'café', '世界', 'tail']],
            \ 'line_literal': [['head', 'old', 'tail'], 2, 2,
            \                  ['quote " and | pipe', 'back\slash', '+ plus'],
            \                  ['head', 'quote " and | pipe', 'back\slash', '+ plus', 'tail']],
            \ }

func! s:LineCase(spec) abort
    let [input, first, last, replacement, expected] = a:spec
    let original = s:Open('source.txt', input)
    let narrowed = s:Narrow(first, last, '')
    call s:Buffer(original, input, 'narrowing is non-destructive')
    call s:Replace(replacement)
    write
    call s:Buffer(original, expected, 'write-back content')
    call assert_equal(narrowed, bufnr('%'), 'write leaves narrowed window active')
    call assert_false(&l:modified, 'successful write clears modified flag')
endfunc

" Write-back and buffer/window lifecycle ----------------------------------
func! s:Test_single_window() abort
    let original = s:Open('source.txt', ['head', 'old', 'tail'])
    call s:Narrow(2, 2, '!')
    call assert_equal(1, winnr('$'), 'NR! should not split')
    call s:Replace(['new', 'extra'])
    write
    call s:Buffer(original, ['head', 'new', 'extra', 'tail'], 'NR! sync')
    call assert_equal(['head', 'new', 'extra', 'tail'], readfile('source.txt'), 'NR! saves original file')
endfunc

func! s:Test_repeated_split() abort
    let original = s:Open('source.txt', ['before', 'target', 'after'])
    call s:Narrow(2, 2, '')
    call s:Replace(['A', 'B'])
    write
    call s:Buffer(original, ['before', 'A', 'B', 'after'], 'first write')
    write
    call s:Buffer(original, ['before', 'A', 'B', 'after'], 'unchanged second write')
    call s:Replace(['C'])
    write
    call s:Buffer(original, ['before', 'C', 'after'], 'third write after shrinking')
endfunc

func! s:Test_repeated_single() abort
    " Regression: switching back and forth after NR! must not duplicate lines.
    let original = s:Open('source.txt', ['one', 'two', 'three', 'four'])
    let narrowed = s:Narrow(1, 4, '!')
    call assert_equal(0, append(line('$'), 'Added Line'))
    write
    b#
    call assert_equal(original, bufnr('%'))
    call s:Switch(narrowed)
    write
    b#
    b#
    call assert_equal(narrowed, bufnr('%'))
    call assert_equal(0, append(line('$'), 'Added another Line'))
    write
    let expected = ['one', 'two', 'three', 'four', 'Added Line', 'Added another Line']
    call s:Buffer(original, expected, 'repeated NR! synchronization')
    call assert_equal(expected, readfile('source.txt'))
endfunc

func! s:Test_write_and_close() abort
    let original = s:Open('source.txt', ['head', 'old', 'tail'])
    call s:Narrow(2, 2, '')
    call s:Replace(['new'])
    wq
    call assert_equal(1, winnr('$'), 'wq closes only the narrowed split')
    call assert_equal(original, bufnr('%'))
    call s:Current(['head', 'new', 'tail'], 'closed split wrote back')
endfunc

func! s:Test_widen_command() abort
    let original = s:Open('source.txt', ['head', 'old', 'tail'])
    let narrowed = s:Narrow(2, 2, '')
    call s:Replace(['new'])
    WR
    call assert_equal(narrowed, bufnr('%'), 'WR leaves narrowed buffer open')
    call s:Buffer(original, ['head', 'new', 'tail'], 'WR writes back')
endfunc

func! s:Test_widen_close() abort
    let original = s:Open('source.txt', ['head', 'old', 'tail'])
    let narrowed = s:Narrow(2, 2, '')
    call s:Replace(['new'])
    WR!
    call assert_false(bufexists(narrowed), 'WR! wipes the narrowed buffer')
    call assert_equal(original, bufnr('%'))
    call s:Current(['head', 'new', 'tail'], 'WR! writes back before closing')
endfunc

func! s:Test_discard_changes() abort
    let input = ['head', 'old', 'tail']
    let original = s:Open('source.txt', input)
    let narrowed = s:Narrow(2, 2, '')
    call s:Replace(['discard me'])
    bwipeout!
    call assert_false(bufexists(narrowed))
    call s:Buffer(original, input, 'discard must not write back')
    call assert_equal(input, readfile('source.txt'))
    call assert_true(getbufvar(original, '&modifiable'))
endfunc

func! s:Test_disk_write_split() abort
    let input = ['head', 'old', 'tail']
    let original = s:Open('source.txt', input)
    let original_win = win_getid()
    call s:Narrow(2, 2, '')
    call s:Replace(['new'])
    write
    let expected = ['head', 'new', 'tail']
    call s:Buffer(original, expected, 'split write updates original buffer')
    call assert_equal(input, readfile('source.txt'), 'split write does not implicitly save file')
    call s:Goto(original_win)
    write
    call assert_equal(expected, readfile('source.txt'), 'writing original persists changes')
endfunc

" Highlighting, protection, status and configuration ----------------------
func! s:Test_highlight_cleanup() abort
    let original = s:Open('source.txt', ['head', 'target', 'tail'])
    let original_win = win_getid()
    call matchadd('Search', 'head')
    let before = getmatches()
    call s:Narrow(2, 2, '')
    call assert_true(len(getmatches(original_win)) > len(before), 'NR adds highlighting')
    call s:Replace(['changed'])
    wq
    call assert_equal(original, bufnr('%'))
    call assert_equal(before, getmatches(), 'only plugin matches removed after closing')
    call s:Current(['head', 'changed', 'tail'], 'highlight cleanup does not lose content')
endfunc

func! s:Test_no_highlight() abort
    let g:nrrw_rgn_nohl = 1
    let original = s:Open('source.txt', ['head', 'old', 'tail'])
    let original_win = win_getid()
    let before = getmatches()
    call s:Narrow(2, 2, '')
    call assert_equal(before, getmatches(original_win), 'nohl disables highlighting')
    call s:Replace(['new'])
    write
    call s:Buffer(original, ['head', 'new', 'tail'], 'nohl does not disable synchronization')
endfunc

func! s:Test_protect_original() abort
    let original = s:Open('source.txt', ['head', 'old', 'tail'])
    call assert_true(&l:modifiable)
    call s:Narrow(2, 2, '')
    call assert_false(getbufvar(original, '&modifiable'), 'original protected while narrowing')
    bwipeout
    call assert_true(getbufvar(original, '&modifiable'), 'original unprotected on cleanup')
endfunc

func! s:Test_readonly_original() abort
    let input = ['head', 'old', 'tail']
    let original = s:Open('source.txt', input)
    setlocal readonly
    call s:Narrow(2, 2, '')
    call s:Replace(['must not overwrite'])
    write
    call s:Buffer(original, input, 'read-only original must not be overwritten')
    call assert_equal(input, readfile('source.txt'))
    call assert_true(getbufvar(original, '&readonly'))
endfunc

func! s:Test_unprotected_original() abort
    let g:nrrw_rgn_protect = 'n'
    let original = s:Open('source.txt', ['head', 'old', 'tail'])
    call s:Narrow(2, 2, '')
    call assert_true(getbufvar(original, '&modifiable'), 'protection can be disabled')
    call s:Replace(['new'])
    write
    call s:Buffer(original, ['head', 'new', 'tail'], 'unprotected write-back')
endfunc

func! s:Test_vertical_split() abort
    let g:nrrw_rgn_vert = 1
    let original = s:Open('source.txt', ['head', 'old', 'tail'])
    let original_win = win_getid()
    call s:Narrow(2, 2, '')
    let pos1 = win_screenpos(original_win)
    let pos2 = win_screenpos(win_getid())
    call assert_equal(2, winnr('$'))
    call assert_equal(pos1[0], pos2[0], 'vertical splits start on same screen row')
    call assert_notequal(pos1[1], pos2[1], 'vertical splits occupy different columns')
    call s:Replace(['new'])
    write
    call s:Buffer(original, ['head', 'new', 'tail'], 'vertical split synchronization')
endfunc

func! s:Test_status() abort
    let original = s:Open('file with spaces.txt', ['head', 'one', 'two', 'tail'])
    call assert_equal({}, nrrwrgn#NrrwRgnStatus(), 'non-narrowed buffer has empty status')
    call s:Narrow(2, 3, '')
    let info = nrrwrgn#NrrwRgnStatus()
    call assert_false(empty(info), 'narrowed buffer has a status dict')
    call assert_equal(fnamemodify('file with spaces.txt', ':p'), get(info, 'fullname', ''))
    call assert_equal(2, get(info, 'start', [-1, -1])[1])
    call assert_equal(3, get(info, 'end', [-1, -1])[1])
    call assert_equal(0, get(info, 'multi', -1))
    call assert_equal(1, get(info, 'enabled', -1))
    call s:Replace(['ONE', 'TWO'])
    write
    call s:Buffer(original, ['head', 'ONE', 'TWO', 'tail'], 'filename containing spaces')
endfunc

func! s:Test_sync_toggle() abort
    let input = ['head', 'old', 'tail']
    let original = s:Open('source.txt', input)
    let narrowed = s:Narrow(2, 2, '')
    NRNoSyncOnWrite
    call assert_equal('', &l:buftype, 'disabled buffer has ordinary buftype')
    call s:Replace(['detached edit'])
    write
    call s:Buffer(original, input, 'disabled sync must not modify source')
    call s:Switch(narrowed)
    NRSyncOnWrite
    call assert_equal('acwrite', &l:buftype, 're-enabled buffer has acwrite')
    write
    call s:Buffer(original, ['head', 'detached edit', 'tail'], 're-enabled sync writes back')
endfunc

" Selection modes and public commands ------------------------------------
func! s:Test_visual_line() abort
    let original = s:Open('source.txt', ['head', 'one', 'two', 'tail'])
    call cursor(2, 1)
    execute "normal! Vj\<Esc>"
    NRV
    call s:Current(['one', 'two'], 'linewise visual selection')
    call s:Replace(['ONE', 'TWO'])
    write
    call s:Buffer(original, ['head', 'ONE', 'TWO', 'tail'], 'linewise visual sync')
endfunc

func! s:Test_visual_char() abort
    let original = s:Open('source.txt', ['head', 'AA hello ZZ', 'tail'])
    call cursor(2, 4)
    execute "normal! v4l\<Esc>"
    NRV
    call s:Current(['hello'], 'characterwise selection')
    call s:Replace(['WORLD'])
    write
    call s:Buffer(original, ['head', 'AA WORLD ZZ', 'tail'], 'preserve prefix and suffix')
endfunc

func! s:Test_visual_multiline() abort
    let original = s:Open('source.txt', ['head', 'AA one', 'two ZZ', 'tail'])
    call cursor(2, 4)
    execute "normal! vjh\<Esc>"
    NRV
    call s:Current(['one', 'two'], 'multiline characterwise selection')
    call s:Replace(['ONE', 'TWO'])
    write
    call s:Buffer(original, ['head', 'AA ONE', 'TWO ZZ', 'tail'], 'multiline visual write-back')
endfunc

func! s:Test_visual_block() abort
    let original = s:Open('source.txt', ['head', 'aXXz', 'bYYz', 'cZZz', 'tail'])
    call cursor(2, 2)
    execute "normal! \<C-v>2jl\<Esc>"
    NRV
    call s:Current(['XX', 'YY', 'ZZ'], 'visual block selection')
    call s:Replace(['11', '22', '33'])
    write
    call s:Buffer(original, ['head', 'a11z', 'b22z', 'c33z', 'tail'], 'block write-back preserves columns')
endfunc

func! s:Test_visual_mapping() abort
    let original = s:Open('source.txt', ['head', 'one', 'two', 'tail'])
    call cursor(2, 1)
    normal Vj,nr
    call s:Current(['one', 'two'], '<Leader>nr visual mapping')
    call s:Replace(['ONE', 'TWO'])
    write
    call s:Buffer(original, ['head', 'ONE', 'TWO', 'tail'], 'mapping write-back')
endfunc

func! s:Test_last_region() abort
    let original = s:Open('source.txt', ['head', 'AA hello ZZ', 'tail'])
    call cursor(2, 4)
    execute "normal! v4l\<Esc>"
    NRV
    call s:Current(['hello'], 'initial visual range')
    bwipeout
    call assert_equal(original, bufnr('%'))
    NRL
    call s:Current(['hello'], 'NRL reopens previous region')
    call s:Replace(['again'])
    write
    call s:Buffer(original, ['head', 'AA again ZZ', 'tail'], 'NRL write-back')
endfunc

func! s:Test_window_region() abort
    let input = map(range(1, 80), 'printf("line %02d", v:val)')
    let original = s:Open('source.txt', input)
    call cursor(20, 1)
    normal! zt
    redraw!
    let first = line('w0')
    let last = line('w$')
    call assert_true(last >= first, 'window has a valid visible range')
    let visible = getline(first, last)
    NW
    call s:Current(visible, 'NW narrows exactly the visible lines')
    call s:Buffer(original, input, 'NW does not modify source')
endfunc

" Multi-region selection and synchronization ------------------------------
func! s:MultiOrder(count) abort
    let input = []
    let expected = []
    for number in range(1, a:count)
        let text = printf('ITEM%03d', number)
        call extend(input, [text, 'separator'])
        call add(expected, text)
    endfor
    let original = s:Open('ordered.txt', input)
    global/^ITEM/NRP
    NRM
    let actual = filter(getline(1, '$'), 'v:val =~# "^ITEM"')
    call assert_equal(expected, actual, 'regions appear in source order')

    let changed_region = a:count >= 10 ? 10 : 1
    call append(s:UniqueLine(printf('ITEM%03d', changed_region)), 'INSERTED')
    call s:EditLine(printf('ITEM%03d', a:count), 'LAST-EDITED')
    write
    let expected_source = copy(input)
    call insert(expected_source, 'INSERTED', 2 * changed_region - 1)
    let expected_source[-2] = 'LAST-EDITED'
    call s:Buffer(original, expected_source, 'growing an early region preserves later regions')
endfunc

func! s:Test_multi_single() abort
    let original = s:Open('source.txt', ['head', 'one', 'tail'])
    2NRP
    NRM
    call s:CheckMarkers([':2'])
    call s:EditLine('one', 'ONE')
    write
    call s:Buffer(original, ['head', 'ONE', 'tail'], 'single-line multi marker write-back')
endfunc

func! s:Test_multi_adjacent() abort
    let original = s:Open('source.txt', ['head', 'one', 'two', 'tail'])
    2NRP
    3NRP
    NRM
    call s:CheckMarkers([':2-3'])
    call s:EditLine('one', 'ONE')
    call s:EditLine('two', 'TWO')
    write
    call s:Buffer(original, ['head', 'ONE', 'TWO', 'tail'], 'adjacent NRP ranges coalesce')
endfunc

func! s:Test_multi_disjoint() abort
    let input = ['head', 'one', 'two', 'gap', 'three', 'four', 'tail']
    let original = s:Open('source.txt', input)
    2,3NRP
    5,6NRP
    NRM
    call s:CheckMarkers([':2-3', ':5-6'])
    call s:EditLine('one', 'ONE')
    call s:EditLine('four', 'FOUR')
    call s:Buffer(original, input, 'multi edits are isolated before write')
    write
    call s:Buffer(original, ['head', 'ONE', 'two', 'gap', 'three', 'FOUR', 'tail'], 'disjoint multi-region write-back')
endfunc

func! s:Test_multi_resize() abort
    let original = s:Open('source.txt', ['head', 'A', 'B', 'gap', 'C', 'D', 'tail'])
    2,3NRP
    5,6NRP
    NRM
    call assert_equal(0, append(s:UniqueLine('B'), 'new'))
    call assert_equal(0, deletebufline(bufnr('%'), s:UniqueLine('D')))
    write
    call s:Buffer(original, ['head', 'A', 'B', 'new', 'gap', 'C', 'tail'], 'adjust second region after resizing first')
endfunc

func! s:Test_multi_repeated_write() abort
    " Regression for #95: the range in a start marker is informational, so the
    " regions must still be found, and keep their boundaries, on later writes.
    let original = s:Open('source.txt',
                \ ['keep 1', 'first A', 'first B', 'keep 4', 'keep 5', 'second A', 'keep 7'])
    2,3NRP
    6NRP
    NRM
    call s:CheckMarkers([':2-3', ':6'])
    " Resize the first region before the first write.
    call assert_equal(0, deletebufline(bufnr('%'), s:UniqueLine('first B')))
    write
    call s:Buffer(original, ['keep 1', 'first A', 'keep 4', 'keep 5', 'second A', 'keep 7'],
                \ 'first write after shrinking the first region')
    " Then modify the other region and write again.
    call s:EditLine('second A', 'second A edited')
    write
    call s:Buffer(original, ['keep 1', 'first A', 'keep 4', 'keep 5', 'second A edited', 'keep 7'],
                \ 'second write keeps the region boundaries')
endfunc

func! s:Test_multi_emptied_region() abort
    " An emptied region has no lines left, a later write must not delete others.
    let original = s:Open('source.txt',
                \ ['keep 1', 'first A', 'first B', 'keep 4', 'keep 5', 'second A', 'keep 7'])
    2,3NRP
    6NRP
    NRM
    call assert_equal(0, deletebufline(bufnr('%'), s:UniqueLine('first A'), s:UniqueLine('first B')))
    write
    call s:Buffer(original, ['keep 1', 'keep 4', 'keep 5', 'second A', 'keep 7'],
                \ 'first write after emptying the first region')
    call s:EditLine('second A', 'second A edited')
    write
    call s:Buffer(original, ['keep 1', 'keep 4', 'keep 5', 'second A edited', 'keep 7'],
                \ 'second write after an emptied region')
endfunc

func! s:Test_multi_buffers() abort
    " Regression for range-bearing start markers (e6f29bd).
    let first = s:Open('first file.txt', ['first', 'keep first'])
    1NRP
    let second = s:Open('second.txt', ['keep second', 'second', 'third'])
    2,3NRP
    NRM
    call s:CheckMarkers([':1', ':2-3'])
    call s:EditLine('first', 'FIRST')
    call s:EditLine('second', 'SECOND')
    call s:EditLine('third', 'THIRD')
    write
    call s:Buffer(first, ['FIRST', 'keep first'], 'first source written back')
    call s:Buffer(second, ['keep second', 'SECOND', 'THIRD'], 'second source written back')
endfunc

func! s:Test_multi_unprepare() abort
    let original = s:Open('source.txt', ['head', 'one', 'two', 'tail'])
    2,3NRP
    2NRUnprepare
    NRM
    call s:CheckMarkers([':3'])
    call assert_equal(0, count(getline(1, '$'), 'one'), 'unprepared line excluded')
    call s:EditLine('two', 'TWO')
    write
    call s:Buffer(original, ['head', 'one', 'TWO', 'tail'], 'unprepare changes selection')
endfunc

func! s:Test_multi_reset() abort
    let original = s:Open('source.txt', ['head', 'one', 'two', 'tail'])
    2NRP
    NRP!
    3NRP
    NRM
    call s:CheckMarkers([':3'])
    call assert_equal(0, count(getline(1, '$'), 'one'), 'reset dropped old selection')
    call s:EditLine('two', 'TWO')
    write
    call s:Buffer(original, ['head', 'one', 'TWO', 'tail'], 'NRP! clears prepared regions')
endfunc

func! s:Test_multi_empty() abort
    let input = ['one', 'two']
    let original = s:Open('source.txt', input)
    NRM
    call assert_equal(original, bufnr('%'), 'NRM with no prepared range is non-destructive')
    call assert_equal(1, winnr('$'))
    call s:Current(input, 'no selection leaves original intact')
endfunc

" Multiple independent windows and diff views -----------------------------
func! s:Test_independent_regions() abort
    let g:nrrw_rgn_protect = 'n'
    let original = s:Open('source.txt', ['head', 'A', 'B', 'gap', 'C', 'D', 'tail'])
    let original_win = win_getid()
    call s:Narrow(2, 3, '')
    let first_win = win_getid()
    call s:Goto(original_win)
    call s:Narrow(5, 6, '')
    let second_win = win_getid()
    call assert_notequal(first_win, second_win)
    call s:Goto(first_win)
    call s:Replace(['A', 'B', 'inserted'])
    write
    call s:Goto(second_win)
    call s:Replace(['changed'])
    write
    call s:Buffer(original, ['head', 'A', 'B', 'inserted', 'gap', 'changed', 'tail'],
                \ 'second region follows line-count changes in first region')
endfunc

func! s:Test_merge_conflict() abort
    let input = ['header', '<<<<<<< HEAD', 'left', '=======', 'right', '>>>>>>> branch', 'footer']
    let original = s:Open('conflict.txt', input)
    setlocal filetype=
    call cursor(3, 1)
    NUD
    let panes = s:DiffWindows()
    call assert_equal(2, len(panes), 'two merge conflict diff windows')
    call assert_true(index(panes, ['left']) >= 0, 'left side of conflict')
    call assert_true(index(panes, ['right']) >= 0, 'right side of conflict')
    call s:Buffer(original, input, 'viewing a conflict does not change it')
endfunc

func! s:Test_unified_diff() abort
    let input = ['@@ -1,2 +1,2 @@', ' same', '-old', '+new']
    let original = s:Open('change.diff', input)
    setlocal filetype=diff
    call cursor(2, 1)
    NUD
    let panes = s:DiffWindows()
    call assert_equal(2, len(panes), 'two unified diff windows')
    call assert_true(index(panes, [' same', '-old']) >= 0, 'old side of diff')
    call assert_true(index(panes, [' same', '+new']) >= 0, 'new side of diff')
    call s:Buffer(original, input, 'viewing a diff does not change it')
endfunc

" Dispatch only after all test functions have been defined. A result file is
" mandatory: Vim returning 0 after an unintended quit must not count as PASS.
try
    execute 'source ' . fnameescape($NR_ROOT . '/plugin/NrrwRgn.vim')
    if has_key(s:line_cases, $NR_CASE)
        call s:LineCase(s:line_cases[$NR_CASE])
    elseif $NR_CASE =~# '^multi_order_\d\+$'
        call s:MultiOrder(str2nr(matchstr($NR_CASE, '\d\+$')))
    elseif exists('*s:Test_' . $NR_CASE)
        call call(function('s:Test_' . $NR_CASE), [])
    else
        throw 'Unknown test case: ' . $NR_CASE
    endif
catch
    call add(v:errors, v:exception . ' at ' . v:throwpoint)
endtry
if !empty(v:errors)
    call writefile(v:errors, $NR_RESULT)
    cquit
endif
call writefile(['PASS'], $NR_RESULT)
qa!
