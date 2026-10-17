#!/bin/sh
# Verify that documentation, tests and definition files are in sync:
#  1. every docs/language.md row marked Supported/Partial has a test
#     tests/lang/<id>_*.sml; for a row basis.<name> a test of the Basis
#     Library suite, tests/basis/<name>.sml or tests/basis/<name>_*.sml, will
#     do as well;
#  2. every tests/lang/<id>_*.sml has a row <id> in docs/language.md, and
#     every tests/basis/<name>[_*].sml a row basis.<name>;
#  3. every opcode in runtime/stack/opcodes.def and primitive in runtime/prims.def is mentioned
#     in docs/bytecode.md;
#  4. every top-level structure in lib/basis/*.sml is mentioned in docs/language.md;
#  5. every basis file listed in lib/basis/MANIFEST exists (and vice versa);
#  9. the Deviations table of docs/language.md names, in its Reading column,
#     every reading of the Rune layer that docs/generated/spec/deviations.md
#     lists (written by `make spec` from spec/rune/rune.rs, held to the spec
#     by `make check-spec`), and no reading the layer does not have.
set -u
cd "$(dirname "$0")/.."
status=0
fail() { echo "check-docs: $1"; status=1; }

doc=docs/language.md
rows=$(grep -E '^\| [a-z][a-z0-9.]* \|' "$doc" | sed 's/^| \([^ ]*\) |.*/\1/')
tested=$(grep -E '^\| [a-z][a-z0-9.]* \|' "$doc" | grep -E '\| (Supported|Partial) \|' | sed 's/^| \([^ ]*\) |.*/\1/')

# 1. documented features need tests
for id in $tested; do
  ls tests/lang/"$id"_*.sml > /dev/null 2>&1 && continue
  case "$id" in
    basis.*)
      name=${id#basis.}
      [ -f "tests/basis/$name.sml" ] && continue
      ls tests/basis/"$name"_*.sml > /dev/null 2>&1 && continue
      ;;
  esac
  fail "feature '$id' is documented as implemented in $doc but has no test tests/lang/${id}_*.sml"
done

# duplicate ids
dups=$(echo "$rows" | sort | uniq -d)
[ -n "$dups" ] && fail "duplicate feature ids in $doc: $dups"

# 2. tests need documentation
for f in tests/lang/*.sml; do
  id=$(basename "$f" .sml | sed 's/_.*//')
  if ! echo "$rows" | grep -qx "$id"; then
    fail "test $f has no row '$id' in $doc"
  else
    if ! echo "$tested" | grep -qx "$id"; then
      fail "test $f exists but '$id' is not marked Supported or Partial in $doc"
    fi
  fi
done

basis_tests=0
for f in tests/basis/*.sml; do
  case "$(basename "$f")" in harness.sml|finish.sml) continue ;; esac
  basis_tests=$((basis_tests + 1))
  id=basis.$(basename "$f" .sml | sed 's/_.*//')
  if ! echo "$rows" | grep -qx "$id"; then
    fail "test $f has no row '$id' in $doc"
  elif ! echo "$tested" | grep -qx "$id"; then
    fail "test $f exists but '$id' is not marked Supported or Partial in $doc"
  fi
done

# 3. opcodes and primitives are documented
for op in $(grep -v '^[[:space:]]*#' runtime/stack/opcodes.def | awk 'NF { print $1 }'); do
  grep -q "\`$op[ \`]" docs/bytecode.md || fail "opcode $op (runtime/stack/opcodes.def) is not documented in docs/bytecode.md"
done
# the register bytecode of runtime/register, in its own section
regs=$(sed -n '/^## The register bytecode/,/^## /p' docs/bytecode.md)
for op in $(grep -v '^[[:space:]]*#' runtime/register/regs.def | awk 'NF { print $1 }'); do
  printf '%s\n' "$regs" | grep -q "\`$op[ \`]" || fail "register opcode $op (runtime/register/regs.def) is not documented in docs/bytecode.md, The register bytecode"
done
for p in $(grep -v '^[[:space:]]*#' runtime/prims.def | awk 'NF { print $1 }'); do
  grep -qE "(\`| )$p(\`| )" docs/bytecode.md || fail "primitive $p (runtime/prims.def) is not documented in docs/bytecode.md"
done

# 4. basis structures are documented
for f in lib/basis/*.sml; do
  for s in $(grep -E '^structure [A-Za-z0-9_]+' "$f" | awk '{ print $2 }'); do
    grep -q "\`$s[\`.:]" "$doc" || fail "structure $s ($f) is not mentioned in $doc"
  done
done

# 5. manifest consistency
# (the first column of a line; `rune --basis-check` verifies the others)
manifest_files=$(grep -v -E '^[[:space:]]*(#|$)' lib/basis/MANIFEST | sed 's/[[:space:]]*|.*//')
for f in $manifest_files; do
  [ -f "lib/basis/$f" ] || fail "lib/basis/MANIFEST lists missing file $f"
done
for f in lib/basis/*.sml; do
  echo "$manifest_files" | grep -qx "$(basename "$f")" || fail "$f is not listed in lib/basis/MANIFEST"
done

# 6. every test has an expected output
for f in tests/lang/*.sml; do
  [ -f "${f%.sml}.expected" ] || fail "missing ${f%.sml}.expected"
done
for f in tests/errors/*.sml; do
  [ -f "${f%.sml}.expected" ] || fail "missing ${f%.sml}.expected"
done

# 7. the version is one string. scripts/gen-build-files.sh writes it into
# build/config.sml for the compiler and runtime/version.h for the VM; the manual
# pages are written by hand and once said two different things.
version=$(sed -n 's/^version=\(.*\)$/\1/p' scripts/gen-build-files.sh)
[ -n "$version" ] || fail "scripts/gen-build-files.sh does not set a version"
for page in share/man/rune.1 share/man/runedoc.1 share/man/runeopt.1 share/man/runevm.1; do
  prog=$(basename "$page" .1)
  grep -q "\"$prog $version\"" "$page" ||
    fail "$page does not say \"$prog $version\", the version of scripts/gen-build-files.sh"
done

# 8. every primitive has a definition for the hosts. tests/basis/host/rune-prim.sml
# is ascribed to a signature generated from runtime/prims.def, so a primitive with no
# definition there stops the five xc1 configurations of the Basis Library suite
# compiling -- which make check does not run, and make matrix-quick finds ten
# minutes later. poly_eq, imm_eq and ptr_eq are the three gen-host-basis.sh
# leaves out.
for p in $(awk '!/^#/ && NF && $1 != "poly_eq" && $1 != "imm_eq" && $1 != "ptr_eq" { print $1 }' runtime/prims.def); do
  grep -qE "^[[:space:]]*(fun|val) $p([[:space:]]|\()" tests/basis/host/rune-prim.sml ||
    fail "primitive $p (runtime/prims.def) has no definition in tests/basis/host/rune-prim.sml, so the xc1 configurations will not compile"
done

# 9. the Deviations table of docs/language.md against the generated table of the Rune layer's readings
# (docs/plans/specification.md M10). The hand-written table stays the contract: each of its rows names the readings
# of spec/rune/rune.rs that state it (the Reading column, `name` in backticks, several per row, `--` for an
# implementation fact that is no reading), and the two lists must be equal.
gen=docs/generated/spec/deviations.md
if [ -f "$gen" ]; then
  generated=$(grep -E '^\| `' "$gen" | sed 's/^| `\([^`]*\)`.*/\1/' | sort -u)
  documented=$(sed -n '/^## Deviations from the Definition/,/^## /p' "$doc" | grep -E '^\| ' | grep -v -E '^\| (Topic|---)' |
               awk -F'|' '{ print $(NF-1) }' | grep -o '`[^`]*`' | tr -d '`' | sort -u)
  for r in $generated; do
    printf '%s\n' "$documented" | grep -qx "$r" || fail "reading $r of $gen (spec/rune/rune.rs) is not named in the Reading column of the Deviations table of $doc"
  done
  for r in $documented; do
    printf '%s\n' "$generated" | grep -qx "$r" || fail "the Deviations table of $doc names a reading $r that $gen (the Rune layer, spec/rune/rune.rs) does not have"
  done
else
  fail "$gen is missing: run make spec"
fi

if [ $status = 0 ]; then
  echo "check-docs: OK ($(echo "$tested" | wc -l | tr -d ' ') documented features, $(ls tests/lang/*.sml | wc -l | tr -d ' ') tests, $basis_tests Basis Library suite files, $(printf '%s\n' "$generated" | grep -c . | tr -d ' ') readings of the Rune layer)"
fi
exit $status
