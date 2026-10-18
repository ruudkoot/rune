#!/bin/sh
# check-spec-provers.sh -- the prover steps of `make check-spec` (docs/plans/specification.md, D8 and M9):
# build the generated files of spec/generated/{hol,rocq,lean,isabelle} with each prover that is installed,
# in copies under tests/out/spec/provers/<prover> (a prover writes its products beside the sources), and
# replay the engine's static derivations of three nucleus programs in HOL4 (judge 4 of Testing runespec).
# A prover that is not on PATH is a skip, printed, not a failure (the Constraints: the provers are optional
# at check time); Isabelle runs only under RUNESPEC_ISABELLE=1, since its Poly/ML reserves 40 GB of address
# space, more than the machine rules allow a check (spec/provers/README.md, 1.4).  Every step prints its time.
#   RUNESPEC=bin/runespec-mlton sh scripts/check-spec-provers.sh
set -u
RUNESPEC=${RUNESPEC:-bin/runespec-mlton}
SPECS="spec/sml97/core.rs spec/sml97/modules.rs spec/sml97/programs.rs"
OUT=tests/out/spec/provers
REPLAY="dec.valrec_fn ty.infer.letpoly_id exp.case_match"
status=0

now() { date +%s; }
elapsed() { echo "$(( $(now) - $1 )) s"; }

prepare() {   # prepare PROVER: a fresh copy of the generated files
  rm -rf "$OUT/$1"
  mkdir -p "$OUT/$1"
  cp "spec/generated/$1"/* "$OUT/$1/"
}

# ---- HOL4: the three theories, then the replay of the three derivations ----
if command -v Holmake > /dev/null 2>&1; then
  prepare hol
  t=$(now)
  if (cd "$OUT/hol" && Holmake -j 1 > holmake.log 2>&1); then
    echo "check-spec: HOL4: spec/generated/hol builds (Holmake, $(elapsed $t))"
  else
    echo "check-spec: HOL4: Holmake FAILED on spec/generated/hol ($OUT/hol/holmake.log)"; tail -20 "$OUT/hol/holmake.log"; status=1
  fi
  # The replay of the derivations builds in about eight minutes, so it runs
  # under RUNESPEC_REPLAY=1 (as Isabelle under RUNESPEC_ISABELLE=1) and is
  # skipped with a message otherwise; M9's note has its last result.
  if [ $status = 0 ] && [ "${RUNESPEC_REPLAY:-0}" != 1 ]; then
    echo "check-spec: HOL4: the replay of $REPLAY runs under RUNESPEC_REPLAY=1 (about eight minutes)"
  elif [ $status = 0 ]; then
    rm -rf "$OUT/replay"; mkdir -p "$OUT/replay"
    printf 'INCLUDES = ../hol\n' > "$OUT/replay/Holmakefile"
    for p in $REPLAY; do
      "$RUNESPEC" $SPECS "tests/lang/$p.sml" --replay hol --out "$OUT/replay" > "$OUT/replay/$p.out" 2>&1 || { echo "check-spec: the replay of $p could not be written:"; tail -3 "$OUT/replay/$p.out"; status=1; }
      grep '^replay:' "$OUT/replay/$p.out"
    done
    t=$(now)
    if [ $status = 0 ] && (cd "$OUT/replay" && Holmake -j 1 > holmake.log 2>&1); then
      echo "check-spec: HOL4: the derivations of $REPLAY replay (Holmake, $(elapsed $t))"
    elif [ $status = 0 ]; then
      echo "check-spec: HOL4: the replay FAILED ($OUT/replay/holmake.log)"; tail -20 "$OUT/replay/holmake.log"; status=1
    fi
  fi
else
  echo "check-spec: skipped: Holmake not installed (spec/generated/hol and the replay are not checked)"
fi

# ---- Rocq ----
if command -v coqc > /dev/null 2>&1; then
  prepare rocq
  t=$(now)
  if (cd "$OUT/rocq" && coqc -Q . Spec SpecPrelude.v > coqc.log 2>&1 && coqc -Q . Spec SpecObj.v >> coqc.log 2>&1 && coqc -Q . Spec SpecRules.v >> coqc.log 2>&1); then
    echo "check-spec: Rocq: spec/generated/rocq compiles (coqc, $(elapsed $t))"
  else
    echo "check-spec: Rocq: coqc FAILED on spec/generated/rocq ($OUT/rocq/coqc.log)"; grep -v "^Warning\|register-all\|^All\|^$" "$OUT/rocq/coqc.log" | tail -20; status=1
  fi
else
  echo "check-spec: skipped: coqc not installed (spec/generated/rocq is not checked)"
fi

# ---- Lean 4: -j1 -s 1024 keep it under the address-space cap of the machine rules ----
if command -v lean > /dev/null 2>&1; then
  prepare lean
  t=$(now)
  if (cd "$OUT/lean" && lean -j1 -s 1024 -o SpecPrelude.olean SpecPrelude.lean > lean.log 2>&1 && LEAN_PATH=. lean -j1 -s 1024 -o SpecObj.olean SpecObj.lean >> lean.log 2>&1 && LEAN_PATH=. lean -j1 -s 1024 -o SpecRules.olean SpecRules.lean >> lean.log 2>&1); then
    echo "check-spec: Lean 4: spec/generated/lean compiles (lean, $(elapsed $t))"
  else
    echo "check-spec: Lean 4: lean FAILED on spec/generated/lean ($OUT/lean/lean.log)"; grep -v "^$" "$OUT/lean/lean.log" | tail -20; status=1
  fi
else
  echo "check-spec: skipped: lean not installed (spec/generated/lean is not checked)"
fi

# ---- Isabelle: only when asked, without the address-space cap ----
if [ "${RUNESPEC_ISABELLE:-0}" = 1 ]; then
  if command -v isabelle > /dev/null 2>&1; then
    prepare isabelle
    # the small-heap settings of spec/provers/README.md (1.4), in a user home of the check's own: the components
    # and the HOL and Pure images of ~/.isabelle linked, their build databases copied, so that the JVM and the ML
    # process stay small (no address-space cap here: Poly/ML reserves 40 GB of it before it reads --maxheap; the
    # collector is the launcher's own, a second one makes the JVM refuse to start)
    U=$(pwd)/$OUT/isabelle/userhome
    mkdir -p "$U/.isabelle/etc" "$U/.isabelle/heaps"
    ln -sfn "$HOME/.isabelle/contrib" "$U/.isabelle/contrib"
    for h in "$HOME"/.isabelle/heaps/*; do
      d="$U/.isabelle/heaps/$(basename "$h")"; mkdir -p "$d/log"
      for i in HOL Pure; do
        [ -e "$h/$i" ] && ln -sfn "$h/$i" "$d/$i"
        [ -e "$h/log/$i.db" ] && cp "$h/log/$i.db" "$d/log/"
        [ -e "$h/log/$i.gz" ] && cp "$h/log/$i.gz" "$d/log/"
      done
    done
    cat > "$U/.isabelle/etc/settings" <<'SETTINGS'
init_components "${ISABELLE_COMPONENTS_BASE:-$USER_HOME/.isabelle/contrib}" "$ISABELLE_HOME/Admin/components/main"
ISABELLE_TOOL_JAVA_OPTIONS="-Djava.awt.headless=true -Xms64m -Xmx640m -XX:MaxMetaspaceSize=128m -XX:ReservedCodeCacheSize=64m"
export JAVA_TOOL_OPTIONS="$ISABELLE_TOOL_JAVA_OPTIONS"
ML_OPTIONS="--minheap 300 --maxheap 1500 --enablegcsharing"
SETTINGS
    t=$(now)
    if USER_HOME=$U isabelle build -o threads=1 -D "$OUT/isabelle" > "$OUT/isabelle/build.log" 2>&1; then
      echo "check-spec: Isabelle: spec/generated/isabelle builds (isabelle build, $(elapsed $t))"
    else
      echo "check-spec: Isabelle: isabelle build FAILED on spec/generated/isabelle ($OUT/isabelle/build.log)"; tail -20 "$OUT/isabelle/build.log"; status=1
    fi
  else
    echo "check-spec: skipped: isabelle not installed (spec/generated/isabelle is not checked)"
  fi
else
  echo "check-spec: skipped: Isabelle (RUNESPEC_ISABELLE=1 runs it; its Poly/ML needs 40 GB of address space)"
fi

exit $status
