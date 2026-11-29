#!/bin/sh
# test-kit.sh KIT.tar.gz EXPECTED WORKDIR: `make test-airgap-kit` (docs/testing.md, *The air-gap kit*). Unpacks the
# kit into WORKDIR, runs it at 1/1024 of its sizes believing 4 GiB free (`run.sh --scale 1024 --mem-gb 4`), and
# compares its summary line, without the commit and the check characters, with the first line of EXPECTED that is
# not a comment: the line today's tree gives, which each milestone that changes a case changes with it.
set -u
kit=$1 expected=$2 work=$3
case "$(uname -s)-$(uname -m)" in
  Linux-x86_64) ;;
  *) echo "test-airgap-kit: the kit is for Linux on x86-64, and this is $(uname -s) on $(uname -m): nothing to do"; exit 0 ;;
esac
avail=$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo)
if [ "${avail:-0}" -lt 4718592 ]; then
  echo "test-airgap-kit: needs 4.5 GiB of MemAvailable for --mem-gb 4, and has $((${avail:-0} / 1024)) MiB" >&2
  exit 1
fi
want=$(grep -v -e '^#' -e '^ *$' "$expected" | head -n 1)
mkdir -p "$work" || exit 1
work=$(cd "$work" && pwd)
rm -rf "${work:?}"/rune-big-* "${work:?}/run" "${work:?}/screen.txt"
tar -C "$work" -xzf "$kit" || exit 1
dir=$(echo "$work"/rune-big-*)
ulimit -v 6000000 2>/dev/null
( cd "$dir" && sh run.sh --scale 1024 --mem-gb 4 --work "$work/run" ) > "$work/screen.txt" 2>&1
line=$(tail -n 1 "$work/screen.txt")
case $line in
  "RUNE-BIG "*" #"??) ;;
  *) echo "test-airgap-kit: run.sh ended without its summary line: $work/screen.txt" >&2; tail -n 5 "$work/screen.txt" >&2; exit 1 ;;
esac
sh "$dir/check-line.sh" "$line" >/dev/null || { echo "test-airgap-kit: the line's check characters are wrong: $line" >&2; exit 1; }
got=${line#RUNE-BIG * }
got=${got% #*}
if [ "$got" = "$want" ]; then
  echo "test-airgap-kit: $line"
  exit 0
fi
echo "test-airgap-kit: the summary is not the expected one ($expected)" >&2
echo "  expected: $want" >&2
echo "  got:      $got" >&2
echo "  the cases that did not pass:" >&2
grep -e '^FAIL ' -e '^SKIP ' "$work/screen.txt" | sed 's/^/    /' >&2
echo "  every case's command, status and output: $work/run/run.log" >&2
exit 1
