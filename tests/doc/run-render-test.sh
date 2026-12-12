#!/bin/sh
# End-to-end test for runedoc --render, --artifacts-program, --artifacts-dir,
# --existing-manifest incremental skip, DocSite .svg lifecycle, and static SVG
# safety verifier (Milestones M5 & M6).
set -eu

root=$(cd "$(dirname "$0")/../.." && pwd)
cd "$root"

runedoc=${RUNEDOC:-bin/runedoc}
rune=${RUNE:-bin/rune}
runevm=${RUNEVM:-bin/runevm}
work=$(mktemp -d "${TMPDIR:-/tmp}/runedoc-render-test.XXXXXX")
trap 'rm -rf "$work"' EXIT

site="$work/site"
prog="$work/prog/render.sml"

# 1. End-to-end --render on tests/doc/figures.lib
"$runedoc" --lib lib --library ./tests/doc/figures.lib --out "$site" --title figures --render

for f in \
  "$site/artifacts.tsv" \
  "$site/fig/FIGURES_DOC-overview-overview.svg" \
  "$site/fig/FIGURES_DOC-val-makebox.svg" \
  "$site/fig/str-FiguresDoc.svg"
do
  [ -s "$f" ] || { echo "FAIL: missing or empty $f" >&2; exit 1; }
done

# Verify manifest header and sorted rows
head -n 1 "$site/artifacts.tsv" | grep -qF "$(printf 'id\tkind\tpage\tanchor\tsource_hash\tpath\tcontent_hash\tbytes')" \
  || { echo "FAIL: bad artifacts.tsv header" >&2; exit 1; }

# Verify GFM image + <details><summary>Code</summary> + fenced sml in .md
grep -qF '![Minimal empty canvas with explicit FontBook.default () and white background.](../fig/FIGURES_DOC-overview-overview.svg)' "$site/sig/FIGURES_DOC.md" \
  || { echo "FAIL: missing overview image in FIGURES_DOC.md" >&2; exit 1; }
grep -qF '![Deterministic seeded rectangle figure.](../fig/FIGURES_DOC-val-makebox.svg)' "$site/sig/FIGURES_DOC.md" \
  || { echo "FAIL: missing val-makebox image in FIGURES_DOC.md" >&2; exit 1; }
grep -qF '<details><summary>Code</summary>' "$site/sig/FIGURES_DOC.md" \
  || { echo "FAIL: missing <details> in FIGURES_DOC.md" >&2; exit 1; }
grep -qF '![Structure-level figure using makeBox.](../fig/str-FiguresDoc.svg)' "$site/str/FiguresDoc.md" \
  || { echo "FAIL: missing str-FiguresDoc image in FiguresDoc.md" >&2; exit 1; }

# Snapshot bytes for later byte-identity assertions
cp -R "$site/fig" "$work/fig.orig"
cp "$site/artifacts.tsv" "$work/artifacts.tsv.orig"

# 2. --check passes BOTH with --artifacts-dir AND without --artifacts-dir
"$runedoc" --lib lib --library ./tests/doc/figures.lib --out "$site" --title figures --artifacts-dir "$site" --check
"$runedoc" --lib lib --library ./tests/doc/figures.lib --out "$site" --title figures --check

# 3. Incremental no-op re-run with --existing-manifest skips rune/runevm completely
"$runedoc" --lib lib --library ./tests/doc/figures.lib --out "$site" --title figures --render \
  --existing-manifest "$site/artifacts.tsv" --rune /nonexistent/rune --runevm /nonexistent/runevm

for f in FIGURES_DOC-overview-overview.svg FIGURES_DOC-val-makebox.svg str-FiguresDoc.svg; do
  cmp -s "$work/fig.orig/$f" "$site/fig/$f" || { echo "FAIL: $f changed after cached re-run" >&2; exit 1; }
done
cmp -s "$work/artifacts.tsv.orig" "$site/artifacts.tsv" || { echo "FAIL: artifacts.tsv changed after cached re-run" >&2; exit 1; }

# 4. --artifacts-program with --existing-manifest writes nothing when all cached
"$runedoc" --lib lib --library ./tests/doc/figures.lib --artifacts-program "$prog" --existing-manifest "$site/artifacts.tsv"
if [ -e "$prog" ] || [ -e "$work/prog/render.build" ]; then
  echo "FAIL: --artifacts-program emitted files despite matching --existing-manifest" >&2
  exit 1
fi

# 5. Tampering with one SVG (both byte-size mismatch and same-size content_hash mismatch) fails --check
printf '<svg/>' > "$site/fig/str-FiguresDoc.svg"
if "$runedoc" --lib lib --library ./tests/doc/figures.lib --out "$site" --title figures --check 2>"$work/tamper1.err"; then
  echo "FAIL: --check accepted size-tampered SVG" >&2
  exit 1
fi
grep -qF "byte count mismatch" "$work/tamper1.err" || { echo "FAIL: expected byte count mismatch diagnostic, got: $(cat "$work/tamper1.err")" >&2; exit 1; }

# Same-size content_hash mismatch
cp "$work/fig.orig/str-FiguresDoc.svg" "$site/fig/str-FiguresDoc.svg"
sed 's/data-rune-background="true"/data-rune-background="TRUE"/' "$work/fig.orig/str-FiguresDoc.svg" > "$site/fig/str-FiguresDoc.svg"
if "$runedoc" --lib lib --library ./tests/doc/figures.lib --out "$site" --title figures --check 2>"$work/tamper2.err"; then
  echo "FAIL: --check accepted content_hash-tampered SVG" >&2
  exit 1
fi
grep -qF "content_hash mismatch" "$work/tamper2.err" || { echo "FAIL: expected content_hash mismatch diagnostic, got: $(cat "$work/tamper2.err")" >&2; exit 1; }

# Restore via --render
"$runedoc" --lib lib --library ./tests/doc/figures.lib --out "$site" --title figures --render \
  --existing-manifest "$site/artifacts.tsv"
cmp -s "$work/fig.orig/str-FiguresDoc.svg" "$site/fig/str-FiguresDoc.svg" || { echo "FAIL: tampered SVG was not restored" >&2; exit 1; }
cmp -s "$work/artifacts.tsv.orig" "$site/artifacts.tsv" || { echo "FAIL: artifacts.tsv mismatch after restore" >&2; exit 1; }

# 6. Source comment edit -> source_hash mismatch caught by --check
cp -R tests/doc/figures.lib "$work/lib_edit"
site_edit="$work/site_edit"
"$runedoc" --lib lib --library "$work/lib_edit" --out "$site_edit" --title figures --render
"$runedoc" --lib lib --library "$work/lib_edit" --out "$site_edit" --title figures --check
sed 's/widthPt = 40.0/widthPt = 44.0/' "$work/lib_edit/figures.sml" > "$work/lib_edit/figures.sml.new"
mv "$work/lib_edit/figures.sml.new" "$work/lib_edit/figures.sml"
if "$runedoc" --lib lib --library "$work/lib_edit" --out "$site_edit" --title figures --check 2>"$work/source_hash.err"; then
  echo "FAIL: --check accepted edited figure source comment" >&2
  exit 1
fi
grep -qF "source_hash" "$work/source_hash.err" || { echo "FAIL: expected source_hash mismatch diagnostic, got: $(cat "$work/source_hash.err")" >&2; exit 1; }

# 7. Leftover orphan fig/stale.svg caught by --check, pruned on write, and empty fig/ rmDir on last figure removal
cp -R "$site" "$work/site_orphan"
printf '<svg xmlns="http://www.w3.org/2000/svg" width="10" height="10" viewBox="0 0 10 10"/>\n' > "$work/site_orphan/fig/stale.svg"
if "$runedoc" --lib lib --library ./tests/doc/figures.lib --out "$work/site_orphan" --title figures --check 2>"$work/orphan.err"; then
  echo "FAIL: --check accepted orphan fig/stale.svg" >&2
  exit 1
fi
grep -qF "fig/stale.svg is no longer generated" "$work/orphan.err" || { echo "FAIL: expected orphan fig/stale.svg diagnostic, got: $(cat "$work/orphan.err")" >&2; exit 1; }

"$runedoc" --lib lib --library ./tests/doc/figures.lib --out "$work/site_orphan" --title figures --render
if [ -e "$work/site_orphan/fig/stale.svg" ]; then
  echo "FAIL: DocSite.write did not prune orphan fig/stale.svg" >&2
  exit 1
fi

# Remove all figures from a library copy -> --check fails, write removes artifacts.tsv + fig/*.svg + empty fig/
cp -R tests/doc/figures.lib "$work/lib_nofig"
cat > "$work/lib_nofig/figures.sml" <<'EOF'
(* A small library with no figures left.

   Area: Graphics *)
signature FIGURES_DOC =
sig
  (* Box dimensions in points. *)
  type box = {w : real, h : real}

  (* `makeBox (w, h)` creates a box of dimensions `(w, h)`. *)
  val makeBox : real * real -> box
end

(* Implementation of `FIGURES_DOC`.

   Implements: FIGURES_DOC *)
structure FiguresDoc : FIGURES_DOC =
struct
  type box = {w : real, h : real}
  fun makeBox (w, h) = {w = w, h = h}
end
EOF

if "$runedoc" --lib lib --library "$work/lib_nofig" --out "$work/site_orphan" --title figures --check 2>"$work/nofig.err"; then
  echo "FAIL: --check accepted leftover artifacts.tsv/fig after all figures removed" >&2
  exit 1
fi
grep -qF "is no longer generated" "$work/nofig.err" || { echo "FAIL: expected stale artifact diagnostic, got: $(cat "$work/nofig.err")" >&2; exit 1; }

"$runedoc" --lib lib --library "$work/lib_nofig" --out "$work/site_orphan" --title figures
if [ -e "$work/site_orphan/artifacts.tsv" ] || [ -e "$work/site_orphan/fig" ]; then
  echo "FAIL: DocSite.write left artifacts.tsv or empty fig/ directory behind" >&2
  exit 1
fi

# 8. Static SVG safety verifier rejects all unsafe/oversized/invalid SVGs
cat > "$work/mk_unsafe.sml" <<'EOF'
local
  val width = Word.wordSize
  fun w63 (h, m, l) = Word.orb (Word.orb (Word.<< (Word.fromInt h, 0w42), Word.<< (Word.fromInt m, 0w21)), Word.fromInt l)
  fun l63 (h, m, l) = Word64.orb (Word64.orb (Word64.<< (Word64.fromInt h, 0w42), Word64.<< (Word64.fromInt m, 0w21)), Word64.fromInt l)
  val p1 = w63 (0x78dde, 0xd8c2f, 0xbca87)
  val p2 = w63 (0x10acab, 0x11e93e, 0x14eb4f)
  val p3 = w63 (0x59599, 0x1d8cf1, 0x1779f9)
  val p4 = w63 (0x17af2, 0x13be15, 0x12ae63)
  val m63 = w63 (0x1fffff, 0x1fffff, 0x1fffff)
  val l1 = l63 (0x78dde, 0xd8c2f, 0xbca87)
  val l2 = l63 (0x10acab, 0x11e93e, 0x14eb4f)
  val l3 = l63 (0x59599, 0x1d8cf1, 0x1779f9)
  val l4 = l63 (0x17af2, 0x13be15, 0x12ae63)
  val lm = l63 (0x1fffff, 0x1fffff, 0x1fffff)
  fun hexOf nibble = CharVector.tabulate (16, fn i => String.sub ("0123456789abcdef", nibble (60 - 4 * i)))
  fun hexWord w = hexOf (fn s => Word.toInt (Word.andb (Word.>> (w, Word.fromInt s), 0wxF)))
  fun hexLong w = hexOf (fn s => Word64.toInt (Word64.andb (Word64.>> (w, Word.fromInt s), 0wxF)))
  fun steps63 s =
    let
      val len = String.size s
      fun byte i = Word.fromInt (Char.ord (String.sub (s, i)))
      fun step (a, b, x) =
        let val a = a + x * p2 and b = b + x * p4
        in (Word.orb (Word.<< (a, 0w31), Word.>> (a, 0w32)) * p1, Word.orb (Word.<< (b, 0w27), Word.>> (b, 0w36)) * p3) end
      fun go (i, a, b) =
        if i + 7 > len then (i, a, b)
        else
          let val x = (((((byte (i + 6) * 0w256 + byte (i + 5)) * 0w256 + byte (i + 4)) * 0w256 + byte (i + 3)) * 0w256 + byte (i + 2)) * 0w256 + byte (i + 1)) * 0w256 + byte i
              val (a, b) = step (a, b, x)
          in go (i + 7, a, b) end
      fun tl (i, m, acc) = if m < i then acc else tl (i, m - 1, acc * 0w256 + byte m)
      val (i, a, b) = go (0, p1, p3)
      val (a, b) = if i < len then step (a, b, tl (i, len - 1, 0w0)) else (a, b)
      val (a, b) = step (a, b, Word.fromInt len)
      fun ending h = let val h = Word.xorb (h, Word.>> (h, 0w33)) * p2 val h = Word.xorb (h, Word.>> (h, 0w29)) * p3 in Word.xorb (h, Word.>> (h, 0w32)) end
    in hexWord (ending a) ^ hexWord (ending b) end
  fun stepsWide s =
    let
      val len = String.size s
      fun byte i = Word.fromInt (Char.ord (String.sub (s, i)))
      fun step (a, b, x) =
        let val a = Word.andb (a + x * p2, m63) and b = Word.andb (b + x * p4, m63)
        in (Word.orb (Word.<< (a, 0w31), Word.>> (a, 0w32)) * p1, Word.orb (Word.<< (b, 0w27), Word.>> (b, 0w36)) * p3) end
      fun go (i, a, b) =
        if i + 7 > len then (i, a, b)
        else
          let val x = (((((byte (i + 6) * 0w256 + byte (i + 5)) * 0w256 + byte (i + 4)) * 0w256 + byte (i + 3)) * 0w256 + byte (i + 2)) * 0w256 + byte (i + 1)) * 0w256 + byte i
              val (a, b) = step (a, b, x)
          in go (i + 7, a, b) end
      fun tl (i, m, acc) = if m < i then acc else tl (i, m - 1, acc * 0w256 + byte m)
      val (i, a, b) = go (0, p1, p3)
      val (a, b) = if i < len then step (a, b, tl (i, len - 1, 0w0)) else (a, b)
      val (a, b) = step (a, b, Word.fromInt len)
      fun ending h =
        let val h = Word.andb (h, m63) val h = Word.andb (Word.xorb (h, Word.>> (h, 0w33)) * p2, m63)
            val h = Word.andb (Word.xorb (h, Word.>> (h, 0w29)) * p3, m63) in Word.xorb (h, Word.>> (h, 0w32)) end
    in hexWord (ending a) ^ hexWord (ending b) end
  fun stepsNarrow s =
    let
      val len = String.size s
      fun stepLong (a, b, x) =
        let val a = Word64.andb (Word64.+ (a, Word64.* (x, l2)), lm) and b = Word64.andb (Word64.+ (b, Word64.* (x, l4)), lm)
        in (Word64.* (Word64.orb (Word64.<< (a, 0w31), Word64.>> (a, 0w32)), l1), Word64.* (Word64.orb (Word64.<< (b, 0w27), Word64.>> (b, 0w36)), l3)) end
      fun go (i, a, b, p, k) =
        if i = len then (a, b, p, k)
        else
          let val p = Word64.orb (p, Word64.<< (Word64.fromInt (Char.ord (String.sub (s, i))), Word.fromInt (8 * k)))
          in if k = 6 then let val (a, b) = stepLong (a, b, p) in go (i + 1, a, b, 0w0, 0) end else go (i + 1, a, b, p, k + 1) end
      val (a, b, p, k) = go (0, l1, l3, 0w0, 0)
      val (a, b) = if k > 0 then stepLong (a, b, p) else (a, b)
      val (a, b) = stepLong (a, b, Word64.fromInt len)
      fun ending h =
        let val h = Word64.andb (h, lm) val h = Word64.andb (Word64.* (Word64.xorb (h, Word64.>> (h, 0w33)), l2), lm)
            val h = Word64.andb (Word64.* (Word64.xorb (h, Word64.>> (h, 0w29)), l3), lm) in Word64.xorb (h, Word64.>> (h, 0w32)) end
    in hexLong (ending a) ^ hexLong (ending b) end
in
  fun hashBytes s = if width = 63 then steps63 s else if width > 63 then stepsWide s else stepsNarrow s
end

val () =
  case CommandLine.arguments () of
    [svgFile, manifestIn, manifestOut] =>
      let
        val ins = TextIO.openIn svgFile
        val svg = TextIO.inputAll ins before TextIO.closeIn ins
        val ch = hashBytes svg
        val nb = Int.toString (String.size svg)
        val insM = TextIO.openIn manifestIn
        val text = TextIO.inputAll insM before TextIO.closeIn insM
        val lines = String.fields (fn c => c = #"\n") text
        fun rewrite l =
          case String.fields (fn c => c = #"\t") l of
            [id, kind, page, anchor, sh, path, _, _] =>
              if id = "str-FiguresDoc" then
                String.concatWith "\t" [id, kind, page, anchor, sh, path, ch, nb]
              else l
          | _ => l
        val outs = TextIO.openOut manifestOut
      in
        TextIO.output (outs, String.concatWith "\n" (List.map rewrite lines));
        TextIO.closeOut outs
      end
  | _ => OS.Process.exit OS.Process.failure
EOF

"$rune" "$work/mk_unsafe.sml" -o "$work/mk_unsafe.rbc"

check_unsafe() {
  case_name="$1"
  expected_err="$2"
  svg_body="$3"
  d="$work/unsafe_$case_name"
  cp -R "$site" "$d"
  printf '%s' "$svg_body" > "$d/fig/str-FiguresDoc.svg"
  "$runevm" "$work/mk_unsafe.rbc" "$d/fig/str-FiguresDoc.svg" "$work/artifacts.tsv.orig" "$d/artifacts.tsv"
  if "$runedoc" --lib lib --library ./tests/doc/figures.lib --out "$d" --title figures --check 2>"$work/unsafe_${case_name}.err"; then
    echo "FAIL: safety verifier accepted $case_name" >&2
    exit 1
  fi
  if ! grep -qF "$expected_err" "$work/unsafe_${case_name}.err"; then
    echo "FAIL: $case_name expected '$expected_err', got: $(cat "$work/unsafe_${case_name}.err")" >&2
    exit 1
  fi
}

big_pad=$(awk 'BEGIN { for (i=0; i<132000; i++) printf "a" }')
check_unsafe "oversized" "exceeds maxSvgBytes" \
  "<svg xmlns=\"http://www.w3.org/2000/svg\" version=\"1.1\" width=\"60\" height=\"40\" viewBox=\"0 0 60 40\"><rect x=\"0\" y=\"0\" width=\"60\" height=\"40\" fill=\"#ffffff\" data-rune-background=\"true\"/><!-- $big_pad --></svg>"

check_unsafe "over_4096pt" "<= 4096.0" \
  '<svg xmlns="http://www.w3.org/2000/svg" version="1.1" width="5000" height="40" viewBox="0 0 5000 40"><rect x="0" y="0" width="5000" height="40" fill="#ffffff" data-rune-background="true"/></svg>'

check_unsafe "script" "<script>" \
  '<svg xmlns="http://www.w3.org/2000/svg" version="1.1" width="60" height="40" viewBox="0 0 60 40"><rect x="0" y="0" width="60" height="40" fill="#ffffff" data-rune-background="true"/><script>alert(1)</script></svg>'

check_unsafe "onload" "onload=" \
  '<svg xmlns="http://www.w3.org/2000/svg" version="1.1" width="60" height="40" viewBox="0 0 60 40" onload="alert(1)"><rect x="0" y="0" width="60" height="40" fill="#ffffff" data-rune-background="true"/></svg>'

check_unsafe "foreignObject" "<foreignObject>" \
  '<svg xmlns="http://www.w3.org/2000/svg" version="1.1" width="60" height="40" viewBox="0 0 60 40"><rect x="0" y="0" width="60" height="40" fill="#ffffff" data-rune-background="true"/><foreignObject width="10" height="10"/></svg>'

check_unsafe "https_uri" "forbidden URI" \
  '<svg xmlns="http://www.w3.org/2000/svg" version="1.1" width="60" height="40" viewBox="0 0 60 40"><rect x="0" y="0" width="60" height="40" fill="#ffffff" data-rune-background="true"/><image width="10" height="10" href="https://example.com/x.png"/></svg>'

check_unsafe "missing_viewBox" "viewBox" \
  '<svg xmlns="http://www.w3.org/2000/svg" version="1.1" width="60" height="40"><rect x="0" y="0" width="60" height="40" fill="#ffffff" data-rune-background="true"/></svg>'

check_unsafe "transparent_bg" "background" \
  '<svg xmlns="http://www.w3.org/2000/svg" version="1.1" width="60" height="40" viewBox="0 0 60 40"><rect x="0" y="0" width="60" height="40" fill="none" data-rune-background="true"/></svg>'

check_unsafe "no_bg" "background" \
  '<svg xmlns="http://www.w3.org/2000/svg" version="1.1" width="60" height="40" viewBox="0 0 60 40"><path d="M0 0L10 10" stroke="#000"/></svg>'

echo "PASS: tests/doc/run-render-test.sh"
