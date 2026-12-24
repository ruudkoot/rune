#!/bin/sh
# run.sh: the air-gap kit's cases (docs/testing.md, *The air-gap kit*). POSIX sh; needs no network, no root and
# no compiler.
#
#   sh run.sh [--scale N] [--mem-gb G] [--only B05,B07] [--engines ijosn] [--time-mult M] [--work DIR] [--keep]
#
# Every case runs as its own process, under ulimit -v, --heap-limit and a timeout, so that an abort, a signal
# or a hang ends that case alone. Each prints one line, and the last line is the summary to send back:
#   PASS|FAIL|SKIP Bnn<engine> name secs [code]
#   RUNE-BIG <commit> s<scale> m<GiB> <passed>/<run> F:<fails> S:<skips> #<check>
# Engines: i interpreter (runevm --jit=off), j JIT baseline (--jit=all), o JIT opt (--jit=all --jit-tier=2),
# s the stack VM (runevm-stack), n the native executable (rune --native). Codes: README.md, *Reading the summary*.
# --scale N divides every object's size by N (sizes stay above 4096); --mem-gb G believes no more than G GiB
# available; --ignore-caps checks no maxLen against the full sizes (for trying the cases
# themselves on a build with today's caps); the full log is WORK/run.log.

KIT=$(cd "$(dirname "$0")" && pwd)
SCALE=1 MEMGB='' ONLY='' ENGINES=ijosn TMULT=1 WORK='' KEEP=0 CAPS=1 TFIX='' VMOPTS='' HLFIX=''
while [ $# -gt 0 ]; do
  case $1 in
    --scale) SCALE=$2; shift 2 ;;
    --mem-gb) MEMGB=$2; shift 2 ;;
    --only) ONLY=$2; shift 2 ;;
    --engines) ENGINES=$2; shift 2 ;;
    --time-mult) TMULT=$2; shift 2 ;;
    --work) WORK=$2; shift 2 ;;
    --keep) KEEP=1; shift ;;
    --ignore-caps) CAPS=0; shift ;;
    --timeout) TFIX=$2; shift 2 ;;   # every case's timeout, in seconds (for testing the kit)
    --vm-opts) VMOPTS=$2; shift 2 ;;
    --heap-limit) HLFIX=$2; shift 2 ;;   # every sized case's heap limit, its address space 1 GiB more (to try a case at full size on a small machine)   # more runevm options for every case (for trying prototypes), e.g. --equality-work N
    *) echo "run.sh: unknown option $1 (see the head of run.sh)" >&2; exit 2 ;;
  esac
done
case $SCALE in ''|*[!0-9]*|0) echo "run.sh: --scale takes a positive integer" >&2; exit 2 ;; esac
case $TMULT in ''|*[!0-9]*|0) echo "run.sh: --time-mult takes a positive integer" >&2; exit 2 ;; esac
case $MEMGB in *[!0-9]*) echo "run.sh: --mem-gb takes a whole number of GiB" >&2; exit 2 ;; esac

WORK=${WORK:-$KIT/work}
mkdir -p "$WORK" || exit 2
WORK=$(cd "$WORK" && pwd)
LOG=$WORK/run.log
RES=$WORK/results.txt
: > "$LOG"; : > "$RES"
cd "$WORK" || exit 2   # what a run leaves (the compiler's .rune of B13) stays in WORK
log() { printf '%s\n' "$*" >> "$LOG"; }

VM=$KIT/rune/runtime/x86_64/runevm
VMS=$KIT/rune/runtime/x86_64/runevm-stack
NAT=$KIT/progs/big-native
RBC=$KIT/progs/big.rbc
SRBC=$KIT/progs/big-stack.rbc
COMMIT=$(sed -n 's/^commit //p' "$KIT/KIT" 2>/dev/null)
COMMIT=${COMMIT:-unknown}

GIB=1073741824
# memory: MemAvailable, or less if --mem-gb says so (bytes)
avail_kb=$(awk '/^MemAvailable:/ {print $2}' /proc/meminfo 2>/dev/null)
[ -n "$avail_kb" ] || avail_kb=$(awk '/^MemFree:/ {print $2}' /proc/meminfo 2>/dev/null)
AVAIL=$(( ${avail_kb:-0} * 1024 ))
if [ -n "$MEMGB" ] && [ $(( MEMGB * GIB )) -lt "$AVAIL" ]; then AVAIL=$(( MEMGB * GIB )); fi
AVAILGB=$(( AVAIL / GIB ))

# a timeout: coreutils' if there is one, else a watchdog in sh
if command -v timeout >/dev/null 2>&1; then HAVE_TIMEOUT=1; else HAVE_TIMEOUT=0; fi
# limited CMD...: run CMD under $UL kB of address space and $T seconds; stdout $OUT, stderr $ERR; sets RC
# the address space the shell has already: a case asks for no more than that
HARDUL=$(ulimit -v 2>/dev/null)
# RUNBIG_WRAP: a command put before every case's (for testing the kit: one that kills or hangs)
limited() {
  [ -n "$TFIX" ] && T=$TFIX
  [ -n "${RUNBIG_WRAP:-}" ] && [ "${PROBING:-0}" = 0 ] && set -- $RUNBIG_WRAP "$@"
  case $HARDUL in ''|unlimited|*[!0-9]*) ;; *) [ "$UL" -gt "$HARDUL" ] && UL=$HARDUL ;; esac
  if [ "$HAVE_TIMEOUT" = 1 ]; then
    ( ulimit -v "$UL" 2>/dev/null || echo "run.sh: no ulimit -v here" >&2; exec timeout -k 30 "$T" "$@" ) >"$OUT" 2>"$ERR"
    RC=$?
  else
    ( ulimit -v "$UL" 2>/dev/null || echo "run.sh: no ulimit -v here" >&2; exec "$@" ) >"$OUT" 2>"$ERR" &
    pid=$!
    ( sleep "$T"; kill -TERM "$pid" 2>/dev/null; sleep 30; kill -KILL "$pid" 2>/dev/null ) &
    dog=$!
    wait "$pid"; RC=$?
    kill "$dog" 2>/dev/null; wait "$dog" 2>/dev/null
  fi
}

# engine E, then the program's arguments: the command that runs the case program there ($HL is --heap-limit)
cmd_for() {
  e=$1; shift
  case $e in
    i) set -- "$VM" --jit=off --heap-limit "$HL" $VMOPTS "$RBC" "$@" ;;
    j) set -- "$VM" --jit=all --heap-limit "$HL" $VMOPTS "$RBC" "$@" ;;
    o) set -- "$VM" --jit=all --jit-tier=2 --heap-limit "$HL" $VMOPTS "$RBC" "$@" ;;
    s) set -- "$VMS" --heap-limit "$HL" $VMOPTS "$SRBC" "$@" ;;
    n) set -- env RUNEVM_OPTIONS="--heap-limit $HL $VMOPTS" "$NAT" "$@" ;;
  esac
  CMD=$*
  limited "$@"
}
# the same for carrying on an image
restore_for() {
  e=$1 img=$2
  case $e in
    i) set -- "$VM" --jit=off --heap-limit "$HL" --restore "$img" ;;
    j) set -- "$VM" --jit=all --heap-limit "$HL" --restore "$img" ;;
    o) set -- "$VM" --jit=all --jit-tier=2 --heap-limit "$HL" --restore "$img" ;;
    s) set -- "$VMS" --heap-limit "$HL" --restore "$img" ;;
    n) set -- env RUNEVM_OPTIONS="--heap-limit $HL --restore $img" "$NAT" ;;
  esac
  CMD=$*
  limited "$@"
}

# what a run came to: R (PASS, FAIL, SKIP) and C (a code), from RC, the first line of OUT and ERR
classify() {
  first=$(head -n 1 "$OUT" 2>/dev/null)
  R=FAIL C=x
  case $first in
    OK*) if [ "$RC" -eq 0 ]; then R=PASS C=; return; fi ;;
    SKIP*) R=SKIP C=P; return ;;
    "NO cap"*) C=c; return ;;
    NO*) C=w; return ;;
    "EXN Size"*) C=z; return ;;
    EXN*) C=e; return ;;
  esac
  if [ "$SECS" -ge "$T" ] && { [ "$RC" -eq 124 ] || [ "$RC" -ge 128 ]; }; then C=t
  elif [ "$RC" -ge 128 ]; then C=k
  elif [ "$RC" -eq 2 ]; then
    if grep -q 'heap limit exceeded' "$ERR"; then C=h
    elif grep -q 'out of memory' "$ERR"; then C=m
    elif grep -q 'equality' "$ERR"; then C=q
    elif grep -q 'stack overflow' "$ERR"; then C=o
    elif grep -q 'fatal error' "$ERR"; then C=f
    else C=a; fi
  fi
}

# one result: the line on the screen, the line in results.txt, the details in the log
report() {   # id engine name result code secs
  if [ -n "$5" ]; then printf '%s %s%s %s %ss %s\n' "$4" "$1" "$2" "$3" "$6" "$5"
  else printf '%s %s%s %s %ss\n' "$4" "$1" "$2" "$3" "$6"; fi
  printf '%s %s %s %s %s\n' "$1" "$2" "$4" "${5:--}" "$6" >> "$RES"
}
detail() {
  log "== $1$2 $3: $R ${C:--} rc=$RC ${SECS}s heap-limit=$HL ulimit-kB=$UL timeout=${T}s"
  log "   $CMD"
  log "   stdout: $(head -c 300 "$OUT" 2>/dev/null | tr '\n' '|')"
  log "   stderr: $(tail -c 600 "$ERR" 2>/dev/null | tr '\n' '|')"
}

wanted() {   # id: whether --only names it
  [ -z "$ONLY" ] && return 0
  case ",$ONLY," in *",$1,"*) return 0 ;; esac
  return 1
}

# sizes: N of a case scaled, NEED its bytes (N times a factor in hundredths), HL its heap limit (an eighth
# more and a GiB: the limit is a ceiling the heap grows to, and the live data is NEED), UL its address space
# (kB), T its timeout (seconds; RATE seconds a GiB beyond 300)
plan() {   # target factor100 rate; TGT the size the program checks the cap against
  N=$(( $1 / SCALE )); [ "$N" -lt 4096 ] && N=4096
  if [ "$CAPS" = 1 ]; then TGT=$1; else TGT=0; fi   # 0: the program checks no cap
  NEED=$(( N / 100 * $2 + N % 100 * $2 / 100 ))
  HL=$(( NEED + NEED / 8 + GIB ))
  UL=$(( (HL + 4 * GIB) / 1024 ))
  if [ -n "$HLFIX" ]; then HL=$HLFIX; UL=$(( (HL + GIB) / 1024 )); fi
  T=$(( (300 + NEED / GIB * $3) * TMULT ))
}

# ---- the engines: each must start and give its probe line, or its cases SKIP (code E) ----
log "kit $KIT commit $COMMIT scale $SCALE avail ${AVAILGB} GiB ($AVAIL bytes) engines $ENGINES timeout-cmd $HAVE_TIMEOUT vm-opts '$VMOPTS' heap-limit '$HLFIX'"
log "$(uname -a 2>/dev/null)"
log "glibc here: $(ldd --version 2>/dev/null | head -n 1); the kit needs: $(sed -n 's/^glibc-needs //p' "$KIT/KIT" 2>/dev/null)"
log "$(cat /etc/redhat-release /etc/os-release 2>/dev/null | head -n 1)"
log "ulimit -v $HARDUL; overcommit_memory $(cat /proc/sys/vm/overcommit_memory 2>/dev/null) ratio $(cat /proc/sys/vm/overcommit_ratio 2>/dev/null); max_map_count $(cat /proc/sys/vm/max_map_count 2>/dev/null)"
log "thp $(cat /sys/kernel/mm/transparent_hugepage/enabled 2>/dev/null) defrag $(cat /sys/kernel/mm/transparent_hugepage/defrag 2>/dev/null); cpus $(getconf _NPROCESSORS_ONLN 2>/dev/null); numa nodes $(ls -d /sys/devices/system/node/node[0-9]* 2>/dev/null | wc -l)"
log "$(grep -E '^(CommitLimit|Committed_AS):' /proc/meminfo 2>/dev/null | tr -s ' ' | tr '\n' ' '); disk free in work $(df -Pk "$WORK" 2>/dev/null | awk 'NR == 2 {print $4}') kB"
log "$(grep -E '^(MemTotal|MemAvailable|SwapTotal):' /proc/meminfo 2>/dev/null | tr -s ' ' | tr '\n' ' ')"
# the kit's files, against its manifest
if command -v sha256sum >/dev/null 2>&1 && [ -f "$KIT/KIT" ]; then
  bad=$(cd "$KIT" && sed -n 's/^sha256 //p' KIT | sha256sum -c 2>/dev/null | grep -c -v ': OK$')
  log "manifest: $bad files differ from KIT"
else bad=; log "manifest: not checked"; fi

OKENG=
for e in $(printf '%s' "$ENGINES" | sed 's/./& /g'); do
  case $e in i|j|o|s|n) ;; *) continue ;; esac
  OUT=$WORK/probe$e.out ERR=$WORK/probe$e.err HL=$GIB UL=$(( 8 * GIB / 1024 )) T=120 RC=0 SECS=0 CMD=-
  case $e in i|j|o) bin=$VM prog=$RBC ;; s) bin=$VMS prog=$SRBC ;; n) bin=$NAT prog=$NAT ;; esac
  if [ -x "$bin" ] && [ -f "$prog" ]; then
    t0=$(date +%s); PROBING=1; cmd_for "$e" probe; PROBING=0; SECS=$(( $(date +%s) - t0 ))
    classify
    # 126, 127, or the loader's complaint: it cannot be run here (a library it is linked against is missing or
    # older than it needs, as a glibc): the machine's, not Rune's
    if [ "$RC" -eq 126 ] || [ "$RC" -eq 127 ] || grep -q -e 'error while loading shared libraries' -e 'GLIBC_' "$ERR"; then
      R=SKIP C=E
    fi
  else R=SKIP C=E; : > "$OUT"; echo "no $bin or $prog" > "$ERR"; fi
  eval "VMKB_$e=\$(sed -n 's/.* vm=\([0-9]*\).*/\1/p' \"\$OUT\")"
  if wanted B00; then report B00 "$e" probe "$R" "$C" "$SECS"; detail B00 "$e" probe; fi
  [ "$R" = PASS ] && OKENG="$OKENG$e"
done
log "engines that start: $OKENG"
MAXLENS=$(head -n 1 "$WORK/probei.out" 2>/dev/null)

# run_case ID NAME ENGINES TARGET FACTOR10 RATE ARGS-KIND: plan, skip or run, report
run_case() {
  id=$1 name=$2 engs=$3
  wanted "$id" || return 0
  for e in $(printf '%s' "$engs" | sed 's/./& /g'); do
    case $ENGINES in *"$e"*) ;; *) continue ;; esac
    OUT=$WORK/$id$e.out ERR=$WORK/$id$e.err RC=0 SECS=0 CMD=-
    case $OKENG in *"$e"*) ;; *) R=SKIP C=E; report "$id" "$e" "$name" SKIP E 0; detail "$id" "$e" "$name"; continue ;; esac
    case_body "$id" "$e"
    report "$id" "$e" "$name" "$R" "$C" "$SECS"
    detail "$id" "$e" "$name"
    [ "$KEEP" = 1 ] || rm -f "$WORK/$id$e.img" "$WORK/$id$e.file"
  done
}

disk_free() { df -Pk "$WORK" 2>/dev/null | awk 'NR == 2 {print $4 * 1024}'; }

# the body of one case on one engine: sets R, C, SECS (and RC for the log)
case_body() {
  id=$1 e=$2
  case $id in
    B01) HL=$GIB UL=$(( 8 * GIB / 1024 )) T=$(( 600 * TMULT ))
         go "$e" size ;;
    B02) budget=$(( AVAIL * 7 / 10 - GIB )); [ "$budget" -lt 0 ] && budget=0
         HL=$(( budget + GIB )) UL=$(( (HL + 4 * GIB) / 1024 )) T=$(( (600 + budget / GIB * 6) * TMULT ))
         go "$e" atmax "$budget" ;;
    B03) HL=67108864 UL=$(( 8 * GIB / 1024 )) T=$(( 300 * TMULT ))
         go "$e" heaplimit Size ;;
    B04) eval "kb=\${VMKB_$e:-0}"
         if [ "${kb:-0}" -eq 0 ]; then R=SKIP C=P; return; fi
         HL=$(( 2 * GIB )) UL=$(( kb + 49152 )) T=$(( 300 * TMULT ))
         go "$e" refused Size "$GIB" ;;
    # Each plan's factor (hundredths of N) is what the case's program holds at its peak (big.sml), the slack
    # beside it: B05 three strings of N bytes; B06, B09 one array of N bytes; B07, B08 one array of N fields or
    # reals (8 bytes each), with the young values B07 makes; B10 two strings of N bytes, since the restored world
    # compares the string it was given with one it builds again (the saving one holds one); B11 three vectors of
    # N elements; B12 the 4 KiB chunks StreamIO reads, the list of them and the string they are concatenated into
    # (two strings' worth). The heap limit is NEED, an eighth more and a GiB (plan).
    B05) plan 4294967312 320 4; fits && go "$e" str "$N" "$TGT" ;;
    B06) plan 68719476736 105 4; fits && go "$e" w8a "$N" "$TGT" ;;
    B07) plan 4294967306 860 10; fits && go "$e" arr "$N" "$TGT" ;;
    B08) plan 8589934592 860 4; fits && go "$e" reals "$N" "$TGT" ;;
    B09) plan 1099511627776 105 4; fits && go "$e" w8a "$N" "$TGT" ;;
    B10) plan 4294967312 210 12; fits || return
         if [ "$(disk_free)" -lt $(( N + N / 4 + 67108864 )) ]; then R=SKIP C=D; return; fi
         img=$WORK/$id$e.img; rm -f "$img"
         go "$e" image "$N" "$TGT" "$img"
         if [ "$R" = PASS ] && grep -q '^OK refused' "$OUT"; then C=r   # a clean refusal passes, noted
         elif [ "$R" = PASS ] && grep -q '^OK saved' "$OUT"; then
           s1=$SECS; mv "$OUT" "$OUT.save"; mv "$ERR" "$ERR.save"
           t0=$(date +%s); restore_for "$e" "$img"; SECS=$(( $(date +%s) - t0 ))
           classify
           if [ "$R" = PASS ] && ! grep -q '^OK restored' "$OUT"; then R=FAIL C=w; fi
           SECS=$(( SECS + s1 ))
         fi ;;
    B11) plan 4294967306 2500 10; fits && go "$e" vec "$N" "$TGT" ;;
    B12) plan 4294967306 260 6; fits || return
         f=$WORK/$id$e.file; rm -f "$f"
         if ! dd if=/dev/zero of="$f" bs=1 count=0 seek="$N" 2>/dev/null; then R=SKIP C=D; return; fi
         used=$(du -k "$f" 2>/dev/null | awk '{print $1 * 1024}')
         if [ "${used:-0}" -gt $(( N / 2 )) ] && [ "$(disk_free)" -lt "$N" ]; then R=SKIP C=D; rm -f "$f"; return; fi
         go "$e" inall "$f" "$N" "$TGT" ;;
    B13) HL=$(( 4 * GIB )) UL=$(( 12 * GIB / 1024 )) T=$(( 900 * TMULT ))
         # n: a native executable, linked with the kit's runtime of rune --native; i: bytecode
         case $e in
           n) made=$WORK/big-made; set -- --native --runtime "$KIT/rune/lib/rune/runtime" ;;
           *) made=$WORK/big.rbc; set -- ;;
         esac
         OUT=$WORK/$id$e.out ERR=$WORK/$id$e.err; rm -f "$made"
         cp "$KIT/src/big.sml" "$WORK/big.sml"   # compiled by its own name, as the kit was made: the name is in the line table
         t0=$(date +%s)
         CMD="$VM --heap-size 67108864 --heap-limit $HL $KIT/rune/lib/rune/rune.rbc --lib $KIT/rune/lib $* big.sml -o $made"
         limited "$VM" --heap-size 67108864 --heap-limit "$HL" "$KIT/rune/lib/rune/rune.rbc" --lib "$KIT/rune/lib" \
                 "$@" big.sml -o "$made"
         if [ "$RC" -ne 0 ]; then
           SECS=$(( $(date +%s) - t0 )); echo "compile failed" > "$OUT"; classify; [ "$C" = x ] && C=a; return
         fi
         # the program it made runs B01 as the shipped one does (the bytecode itself differs: it holds the paths)
         HL=$GIB T=$(( 600 * TMULT )); mv "$OUT" "$OUT.compile"; mv "$ERR" "$ERR.compile"
         case $e in
           n) limited env RUNEVM_OPTIONS="--heap-limit $HL" "$made" size ;;
           *) limited "$VM" --jit=off --heap-limit "$HL" "$made" size ;;
         esac
         SECS=$(( $(date +%s) - t0 ))
         classify
         ref=$(head -n 1 "$WORK/B01$e.out" 2>/dev/null)
         if [ "$R" = PASS ] && [ -n "$ref" ] && [ "$(head -n 1 "$OUT")" != "$ref" ]; then R=FAIL C=w; fi ;;
  esac
}
fits() { if [ "$HL" -gt "$AVAIL" ]; then R=SKIP C=M; return 1; fi; return 0; }
go() {   # engine, then the program's arguments
  e=$1; shift
  t0=$(date +%s); cmd_for "$e" "$@"; SECS=$(( $(date +%s) - t0 ))
  classify
}

run_case B01 size ijosn
run_case B02 atmax i
run_case B03 heaplimit ijosn
run_case B04 refused ijosn
run_case B05 str4g ijosn
run_case B06 w8a64g ijosn
run_case B07 arr4g ijosn
run_case B08 reals8g ijosn
run_case B09 w8a1t i
run_case B10 image ijsn
run_case B11 vec4g ij
run_case B12 inall4g i
run_case B13 compile in

# ---- the summary: per case, the engines grouped by result and code; * for every engine the case ran on ----
summary=$(awk -v commit="$COMMIT" -v scale="$SCALE" -v caps="$( [ "$CAPS" = 1 ] || echo u)" -v mem="$AVAILGB" '
  { id = $1; e = $2; r = $3; c = $4
    if (!(id in seen)) { seen[id] = 1; order[++n] = id }
    all[id] = all[id] e
    if (r == "PASS") pass++
    if (r != "SKIP") run++
    if (r != "PASS" || c != "-") { k = id SUBSEP r SUBSEP c; if (!(k in grp)) keys[id] = keys[id] " " r ":" c; grp[k] = grp[k] e } }
  END {
    f = ""; s = ""; p = ""
    for (i = 1; i <= n; i++) {
      id = order[i]; m = split(keys[id], ks, " ")
      for (j = 1; j <= m; j++) {
        split(ks[j], rc, ":"); es = grp[id SUBSEP rc[1] SUBSEP rc[2]]
        if (es == all[id] && length(es) > 1) es = "*"
        item = id es ":" rc[2]
        if (rc[1] == "FAIL") f = f (f == "" ? "" : ",") item
        else if (rc[1] == "PASS") p = p (p == "" ? "" : ",") item
        else s = s (s == "" ? "" : ",") item
      }
    }
    printf "RUNE-BIG %s s%s%s m%s %d/%d F:%s S:%s", commit, scale, caps, mem, pass, run, (f == "" ? "-" : f), (s == "" ? "-" : s)
    if (p != "") printf " N:%s", p
  }' "$RES")
[ -n "$bad" ] && [ "$bad" -gt 0 ] && summary="$summary K:$bad"
check=$(printf '%s' "$summary" | od -An -tu1 | awk '{ for (i = 1; i <= NF; i++) t += (++k) * $i }
  END { d = "0123456789abcdefghijklmnopqrstuvwxyz"; t %= 1296; printf "%s%s", substr(d, int(t / 36) + 1, 1), substr(d, t % 36 + 1, 1) }')
log "maxlens: $MAXLENS"
log "$summary #$check"
echo "$summary #$check"
