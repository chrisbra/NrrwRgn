#!/bin/bash
#set -x

Test=`basename $PWD`

dir="$(realpath ../..)"
cp 1.txt 1.txt.mod || exit 1

LC_ALL=C vim -u NONE -N -i NONE \
    --cmd "set runtimepath^=$dir noswapfile hidden" \
    -c "sil :so $dir/plugin/NrrwRgn.vim" \
    -c ':e 1.txt.mod' \
    -c 'sil :1,$NR' \
    -c 'call append(line("$"), "Added Line") | wq' \
    -c 'call append(line("$"), string(getmatches())) | wq!' || exit 1

rt=$(diff -uN0 <(cat *.mod) <(cat *.ok))
if [ "$?" -ne 0 ]; then
    printf "$Test failed\n"
    printf "Diff:\n%s\n" "$rt"
    exit 2;
else
    printf "$Test successful!\n"
fi
