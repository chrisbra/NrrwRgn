#!/bin/bash
Test="Test4"
cp 1.txt 1.txt.mod || exit 1
dir="$(realpath ../..)"

LC_ALL=C vim -u NONE -N \
    --cmd "set runtimepath^=$dir" \
    --cmd ':set noswapfile hidden' \
    -c "sil :so $dir/plugin/NrrwRgn.vim" \
    -c ':e 1.txt.mod' \
    -c 'let original = bufnr("%")' \
    -c 'sil :1,$NR!' \
    -c 'let narrowed = bufnr("%")' \
    -c 'call append(line("$"), "Added Line")' \
    -c ':w|b#' \
    -c 'execute "buffer " . narrowed | w | b# | b#' \
    -c 'call append(line("$"), "Added another Line")' \
    -c 'w | execute "buffer " . original | wq!' || exit 1

rt=$(diff -uN0 <(cat *.mod) <(cat *.ok))
if [ "$?" -ne 0 ]; then
    printf "$Test failed\n"
    printf "Diff:\n%s\n" "$rt"
    exit 2;
else
    printf "$Test successful!\n"
fi
