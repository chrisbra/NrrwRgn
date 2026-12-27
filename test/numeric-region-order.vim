set nocompatible
set runtimepath^=.
runtime plugin/NrrwRgn.vim

let region_count = empty($NR_REGION_COUNT) ? 15 : str2nr($NR_REGION_COUNT)
let input = []
let expected = []
for number in range(1, region_count)
  let text = printf('ITEM%03d', number)
  call add(input, text)
  call add(input, 'separator')
  call add(expected, text)
endfor
call setline(1, input)
global/^ITEM/NRP
NRM
let actual = filter(getline(1, '$'), 'v:val =~# "^ITEM"')
call assert_equal(expected, actual, 'region order for ' . region_count . ' matches')
if !empty(v:errors)
  for error in v:errors
    echomsg error
  endfor
  cquit 1
endif
qa!
