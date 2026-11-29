#!/bin/sh
# check-line.sh 'RUNE-BIG ... #cc': whether a retyped summary line's check characters match the rest of it
# (run.sh's own computation: the sum of each byte before " #" times its place, from 1, mod 1296, as two
# base-36 digits: a wrong character or two swapped ones changes it).
line=$1
body=${line% #*}
given=${line##* #}
want=$(printf '%s' "$body" | od -An -tu1 | awk '{ for (i = 1; i <= NF; i++) t += (++k) * $i }
  END { d = "0123456789abcdefghijklmnopqrstuvwxyz"; t %= 1296; printf "%s%s", substr(d, int(t / 36) + 1, 1), substr(d, t % 36 + 1, 1) }')
if [ "$given" = "$want" ]; then echo "check ok: $want"; else echo "check differs: line has $given, its text gives $want (a slip in copying?)"; exit 1; fi
