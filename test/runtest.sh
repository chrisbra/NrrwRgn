#!/bin/sh

status=0
for i in */; do
    cd "$i" || exit 1
    ./cmd.sh || status=1
    rm -f *.mod
    cd - > /dev/null || exit 1
done

exit "$status"
