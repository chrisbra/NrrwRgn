#!/bin/bash
#set -x

Test=`basename $PWD`

dir="$(realpath ../..)"
LC_ALL=C vim -u NONE -N -i NONE \
    --cmd "set runtimepath^=$dir noswapfile hidden" \
    -c "sil :so $dir/plugin/NrrwRgn.vim" \
    -c ':e 1.txt' \
    -c ':saveas! 1.txt.mod' \
    -c 'exe ":1norm VG"|:norm \nr' \
    -c 'sil :$put =\"Added Line\"' \
    -c ':wq' \
    -c ':$put =string(getmatches())' \
    -c ':wq!' || exit 1

rt=$(diff -uN0 <(cat *.mod) <(cat *.ok))
if [ "$?" -ne 0 ]; then
    printf "$Test failed\n"
    printf "Diff:\n%s\n" "$rt"
    exit 2;
else
    printf "$Test successful!\n"
fi
