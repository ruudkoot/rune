# tests/spec/ext/lazy: the programs of the Lazy layer

Ten programs for `spec/ext/lazy.rs`, the lazy-evaluation layer of milestone
M11 (`docs/plans/specification.md`, D13 and M11), each with its `.expected`:
the standard output of SML/NJ 110.99.9 running it with the lazy extension
on.  They are written in SML/NJ's surface syntax of the extension,
`datatype lazy`, `fun lazy`, `val lazy` and `val rec lazy`, which the layer
gives as derived forms over its kernel, the suspension `$ atexp` and the
forcing pattern `$ atpat` (the paper's section 5; SML/NJ keeps `$` internal,
so no program that runs there can write the kernel, and none here does).
Beside the extension they use only `print`, `Int.toString`, `^`, lists
(`length`, `app`), references (`!`, `:=`) and, in one, a signature, a
functor and two structures: what `spec/sml97/prelude.sml` gives the oracle.
None expects a warning, an exit status other than 0 or anything on standard
error, so `.expected` is the whole contract, as for `tests/lang`.

The oracle runs them since M11 (the kernel rules in the engine, the
derived forms in the reference parser of M6, packets through the pattern
judgements: `spec/notes/M11-lazy.md`):

    bin/runespec spec/sml97/core.rs spec/sml97/modules.rs spec/sml97/programs.rs spec/rune/rune.rs spec/ext/lazy.rs tests/spec/ext/lazy/PROG.sml --oracle

prints the `.expected` of each, and

    sh tests/spec/ext/run-ext.sh tests/spec/ext/lazy spec/ext/lazy.rs

judges all ten as `tests/lang` programs over the image of the library (a
step of `make check-spec`): passed 10, failed 0.

## How the expected outputs were made

SML/NJ 110.99.9 (`~/.local/rune-hosts/smlnj/bin/sml`; the `sml` first on
PATH is Debian's 110.79, which has no `lazysml` control) enables the
extension from the REPL with `Control.lazysml := true;` (the documented
`-Clazysml=true` flag is "no such control" in this version; CM's
`lazysml` tool class is the alternative for files).  Each program was run
twice, from this directory, one program at a time, under `ulimit -v
2000000; nice -n 19 timeout 60`:

    printf 'Control.lazysml := true;\nuse "PROG.sml";\n' | sml > ../../../out/spec/ext/lazy/PROG.transcript 2>&1

keeps the REPL's transcript (the types of the bindings, the auxiliary
names SML/NJ makes visible, its warnings), and

    printf 'Control.Print.out := {say = fn _ => (), flush = fn () => ()};\nControl.lazysml := true;\nuse "PROG.sml";\n' | sml @SMLquiet 2>/dev/null | sed '1,/^\[autoloading done\]$/d' > PROG.expected

silences the REPL's printer before the program runs, so that everything
after the autoloading preamble (the first `Control` reference loads the
compiler's control library, through the printer that is being replaced)
is the program's own standard output.  The transcripts are under
`tests/out/spec/ext/lazy/` (not committed: `tests/out/` is ignored), with
`lazy.take_stream.clausal.sml` and its transcript, the evidence of the one
behaviour below in which SML/NJ and the rules part.

## The programs

| program | what it exercises |
|---|---|
| `lazy.force_twice` | a delayed expression forced twice evaluates once (`val lazy`, rules L5 then L4): `before`, `evaluated`, `1`, `1`, `after` |
| `lazy.stream_ones` | an infinite stream: `fun lazy ones ()`, a cyclic `val rec lazy twos`, `fun lazy from n`; `take` of each |
| `lazy.take_stream` | take of a lazy stream: the paper's Figure 3 (`map`, `countdown`, `cutoff` in the even style) with a trace, so that the element past the cut is seen not to be computed |
| `lazy.raise_again` | a suspension whose body raises, caught, forced again raises again, and is memoised once the body returns (reading Lazy.raise) |
| `lazy.val_pattern` | `val lazy` with a wildcard (never evaluated), a variable, a layered pattern whose constructor forces at the binding, and a typed-by-use binding forced later |
| `lazy.fun_mutual` | `fun lazy` mutual recursion, `lazy` per member of the and-chain with a strict member in it; each body runs once, when demanded |
| `lazy.susp_in_ref` | a suspension stored in a reference cell: forced through the cell, it stays forced; the cell's next suspension is evaluated on its own first force |
| `lazy.pattern_clause` | a lazy constructor pattern in a function clause forces the argument when the clause is tried; a variable pattern forces nothing; `head Nil` forces one suspension by two clauses, evaluating once |
| `lazy.functor_stream` | a lazy datatype and a `fun lazy` producer in a functor body, instantiated at `int` and `string` |
| `lazy.need_vs_name` | call-by-need against call-by-name: a suspension forced three times ticks a counter once, a function of unit called three times ticks it thrice |

## What the outputs encode where the paper leaves a choice

The paper (Wadler, Taha and MacQueen 1998) defines the `lazy` forms by
translation into `delay`, `force` and `susp` and leaves the semantics of
the three to the implementation.  Where SML/NJ decides, the `.expected`
files follow it and `spec/ext/lazy.rs` writes the decision as a rule or a
reading:

* **A body that raises is not memoised.** `lazy.raise_again` forces `bad`
  four times: the first two attempts run the body and raise, the third runs
  it and returns, the fourth returns the memoised value (`attempts 3`).
  SML/NJ's `Core.force` updates the cell only on a value; rule L5 updates
  it after the body's evaluation, so a packet leaves the thunk in place
  (reading Lazy.raise).
* **Constructors and functions are strict; only `lazy` suspends.**
  `val lazy s = (print "evaluated\n"; Th 1)` prints at the first force, not
  at the binding (`lazy.force_twice`), because `val lazy` delays its whole
  right-hand side; `Th (tick ())` under `val lazy` ticks when forced
  (`lazy.need_vs_name`).  A lazy constructor applied outside a `lazy`
  binding evaluates its argument at once (the paper's section 3, "a
  semantic subtlety"; the derived form `fn vid' => $ (longvid' vid')`).
* **`val lazy` with a pattern.** The paper gives `val lazy x = e` for a
  variable; SML/NJ accepts any pattern and binds it to `delay (force e)`:
  a wildcard never evaluates `e`, a variable binds the suspension, and a
  layered pattern `t as Cons (h, _)` forces `e` at the binding because its
  inner pattern is a constructor of the lazy datatype (`lazy.val_pattern`:
  `t forced at its binding` before `h = 20`, and `y = 20` without a second
  evaluation).  The layer's derived form is the same for every `pat`, and
  rule L2 types the pattern at the suspension's type.
* **Mixed and-chains.** `fun lazy evens ... and lazy odds ... and take ...`
  (`lazy.fun_mutual`) and `val rec lazy twos = Cons (2, twos)`
  (`lazy.stream_ones`) are accepted by SML/NJ as the paper's section 2.3 and
  Figure 5 describe; the layer's derived forms take `lazy` per member.
  SML/NJ binds the auxiliary function of a `fun lazy` under the name with
  an underscore (`lones_` in the transcripts); the layer's `vid'` is new and
  invisible, and no program names it.
* **A suspension is one cell, wherever it is reached from.**
  `lazy.susp_in_ref` forces the same suspension through a reference and by
  name and sees one evaluation: the suspension is an address of the state
  (rule L3), and the cell, not the reference, is updated (rule L5).
* **Self-dependence diverges.** `val rec lazy x = case x of ...` loops in
  SML/NJ (its `BlackHole` is the cell's initial content, replaced before
  `x` can be forced) and under the rules (L5 finds the thunk again); no
  program exercises it, since the harness has no expectation for a
  non-terminating run.  `Nil = Nil` on a lazy datatype is rejected by SML/NJ
  ("equality type required": the suspension type has no equality) and by
  the layer (reading Lazy.equality); a rejection is not a program of this
  set either.
* **The order in which one match forces its suspensions is SML/NJ's own,
  and the rules' differs.** Written as the paper's three clauses,
  `cutoff 0 xs = [] | cutoff n Nil = [] | cutoff n (Cons (x, xs)) = ...`,
  SML/NJ 110.99.9 forces `xs` in a call `cutoff 0 xs` (its match compiler
  examines the stream before the integer) and `lazy.take_stream` then
  prints `computing 1` for the element past the cut
  (`tests/out/spec/ext/lazy/lazy.take_stream.clausal.transcript`); rules
  109-111 try the clauses in order and never reach the forcing pattern, so
  the oracle would not print it.  The paper's own claim for the even style
  (nothing past the cut is computed) is the rules' behaviour.  The four
  programs with a `take` or `cutoff` test the count before they look at the
  stream (`take 0 _ = [] | take n s = case s of ...`), so that their
  outputs are the same under both (reading Lazy.order), and no `.expected`
  depends on the order.

One thing the programs do not show, since `.expected` records standard
output only, is SML/NJ's warnings: `val Cons (x, _) = s` draws "binding not
exhaustive" from SML/NJ's REPL (in the transcript), where the oracle
reports nothing, restriction 4.11.valbind excepting a top-level val
declaration; neither reaches standard output.
