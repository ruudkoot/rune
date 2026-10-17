# spec/ext: the extension layers

Each file is a layer over `spec/sml97/core.rs` (and, for applicative
functors, `spec/sml97/modules.rs`): a header `spec NAME extends SML97` and
sections that add to the base, composed by the loader (`docs/spec.md`,
*Layers*; `--layers` prints what each adds and replaces).  The first,
`orpat.rs`, is the or-pattern extension of branch xc2 as a layer (D12's
acceptance test); the second, `lazy.rs`, is the lazy-evaluation layer of
M11 (D13: SML/NJ's `lazy` keyword over the `$` kernel of Wadler, Taha and
MacQueen 1998), run end to end by the engine since M11 (its ten programs
pass through the oracle: `spec/notes/M11-lazy.md`); the other two
are the headroom specifications of M2, written in the H1 surface language
from `H-rules-H1.md` and kept as measurements.  They all load in
`--check-spec` mode with no loader warnings (`make check-spec` holds each
to that over the sml97 files):

    bin/runespec spec/sml97/core.rs spec/ext/orpat.rs --check-spec
    bin/runespec spec/sml97/core.rs spec/ext/lazy.rs --check-spec
    bin/runespec spec/sml97/core.rs spec/sml97/modules.rs spec/ext/applicative.rs --check-spec
    bin/runespec spec/sml97/core.rs spec/ext/effects.rs --check-spec

| file | rules | the measurement |
|---|---|---|
| `orpat.rs` | O1 O2 (static), O3-O7 (dynamic) | a grammar production, a phrase class, seven rules and two readings, nothing of the book's file changed |
| `lazy.rs` | L1 L2 (static), L3 L4 L5 (dynamic) | the finished layer of M11, run by the engine: two kernel forms, a type, a thunk in the state's codomain, eight derived forms (SML/NJ's `lazy`; three read as productions, five rewritten in context), three basis entries, six readings, the exception convention extended over the pattern judgements; nothing of the book's file changed; ten programs through the oracle |
| `applicative.rs` | 54a (replaces 54 in intent: a new label, not `rule 54 replaces`), 86a, S1 | adding an Env component is the expensive part; the rule change is one rule |
| `effects.rs` | 8e 11e 12e 14e (replace 8 11 12 14 in intent), 15e (restated) | an accumulating-output convention is the design question; the state convention is the precedent |

## The or-pattern layer and its programs

`orpat.rs` adds `atpat ::= ( pat | orpat )` and `orpat ::= pat < | orpat>`
(xc2's `(p1 | ... | pn)`, n >= 2, right-nested), the static judgement
`C |- orpat => (VE, tau)` with rules O1 and O2 (every alternative elaborates
to the same VE, as finite maps, and the same type), the dynamic judgement
`E, v |- orpat => VE/FAIL` with rules O3-O7 (the first alternative that
matches binds; FAIL when none; O4 and O7 under the tail schema), and the
readings OrPat.order and OrPat.variables (the binding order, the
same-variables check, and the warnings of 4.11 as Rune reports them).

The programs of the extension, `pat.or_alternatives.sml` and
`pat.or_warnings.sml` with their `.expected`, `.cwarn` and `.cargs`
(`--or-patterns`, the flag of the xc2 branch), are copied from
`/home/ruud/rune-xc2/tests/lang` into `tests/spec/ext/orpat/`.  They are
not `tests/lang` programs on this branch, whose parser rejects a bar in a
pattern, so the oracle cannot run them yet: M6's reference parser, generated
from the grammar with this layer's productions, is where
`pat.or_alternatives` passes under the layer and fails without it (the
roadmap's M4 note, "Found at M3").  Until then the layer is composed and
checked only.

## The lazy layer and its programs

`lazy.rs` is `spec Lazy extends SML97`.  Its kernel is the paper's section
5 and SML/NJ's internal representation: `exp ::= $ atexp` allocates an
unevaluated thunk `(atexp, E)` at a fresh address of the state (rule L3,
written with the state as rule 99 is) and has type `tau susp` (L1); `pat ::=
$ atpat` matches a suspension of the pattern's type (L2), forcing it: an
evaluated cell is dereferenced as rule 148 does (L4), an unevaluated one is
evaluated in its own environment and updated before the match, once
(L5, call-by-need); a body that raises leaves the thunk in place (reading
Lazy.raise).  Because L5 evaluates while matching, the layer extends the
exception convention of 6.7 to the three pattern judgements (a `convention`
line that restates `except rule 104`): the packet of a forced body is the
result of the match and, by the convention's extra rules, of rules 109-113,
124-125 and 139-149, none of which is edited.  `susp` is a type name of
arity 1 without equality (reading Lazy.equality), with an empty type
structure in both bases: `$` is a form, not a constructor, so rules 144 and
145 need no second `vid <> ref`, and `$` is reserved (reading Lazy.kernel).
The surface is the paper's section 3 as eight derived forms: `val lazy pat
= exp` is `pat = $ (case exp of $ vid => vid)` (delay of force); `fun lazy`
clauses become a wrapper `vid vid1 ... vidn = $ (vid' vid1 ... vidn)` and
the forced clauses of a new `vid'`, `lazy` per member of the and-chain;
`val rec lazy` ties its knot through reference cells assigned after the
bindings (Figure 5, with `raise Bind` for the paper's `BlackHole`, never
evaluated); `datatype lazy` renames the datatype and its constructors to
strict twins joined by `withtype tycon = tycon' susp`, and every use of a
lazy constructor is rewritten, `fn vid' => $ (longvid' vid')` in an
expression and `$ (longvid' atpat)` in a pattern, which is context-sensitive
(the constructor's declaration decides): the reference parser keeps the
lazy constructors in scope as it rewrites (`src/spec/specparse.sml`,
`lazyEnv`, with the scopes of `let`, `local`, `struct`, structure bindings,
`open` and functors), the forms being marked `context` in the layer and
the `datbind` and `fvalbind` member forms read as productions
(`docs/spec.md`, `derived`).  `force` is neither a reserved word nor a
basis value (a program defines `fun force ($ x) = x` or matches a lazy
constructor), and `$ atexp` is non-expansive iff `atexp` is (reading
4.7.suspension).  Reading Lazy.rec names the paper's odd and even styles
and says what recursion through suspensions means (Rec and rule 126 stand,
a suspension being a value; self-dependence diverges, as in SML/NJ);
reading Lazy.order fixes the forcing order as the matching order of rules
109-111 and 142, which SML/NJ's match compiler does not keep.

The programs, `tests/spec/ext/lazy/lazy.*.sml` with their `.expected`, are
ten: `force_twice` (a delayed expression forced twice evaluates once),
`stream_ones` (an infinite stream by `fun lazy` and a cyclic one by `val
rec lazy`), `take_stream` (the paper's Figure 3 with a trace: nothing past
the cut is computed), `raise_again` (a raising body, caught, raises again
when forced again, then memoises), `val_pattern` (`val lazy` with a
wildcard, a variable and a layered constructor pattern), `fun_mutual`
(`fun lazy` mutual recursion with a strict member), `susp_in_ref` (a
suspension through a reference cell), `pattern_clause` (a lazy constructor
pattern in a function clause), `functor_stream` (a lazy datatype and
producer inside a functor, instantiated twice) and `need_vs_name` (a
counter under call-by-need against call-by-name).  They are written in
SML/NJ's surface (`datatype lazy`, `fun lazy`, `val lazy`, `val rec lazy`),
since SML/NJ 110.99.9 gives programs no `$`, and their `.expected` are its
outputs under `Control.lazysml := true`; `tests/spec/ext/lazy/README.md`
has the invocation and the one behaviour in which SML/NJ and the rules
part (its match compiler forces a stream in `cutoff 0 xs = [] | cutoff n
Nil = [] | ...`, computing an element past the cut; the programs test the
count before the stream so that neither side's output depends on it).  The
oracle runs them, with the layer loaded over the sml97 files, the Rune
layer and the image of the library:

    sh tests/spec/ext/run-ext.sh tests/spec/ext/lazy spec/ext/lazy.rs

passes all ten (a step of `make check-spec` beside the or-pattern layer's;
`spec/notes/M11-lazy.md` has what the engine needed and the results).

## What else must change, re-counted from the files

Counts are of the file's own sections (a `rule` item, an `objects` line, a
`define` item, a `grammar` line) and of the existing rules the file names as
edited.

**Lazy (`lazy.rs`)**, the finished layer (`--check-spec` over the sml97
files: adds 36, replaces 0; 0 loader warnings; the three additions beyond
the layer's own lines are the exception convention over each of the three
pattern judgements)
- rules added: 5 (2 static, 3 dynamic); existing rules edited: 0 (rule 148,
  the match and binding rules, `Rec` and rule 126 are unchanged: a thunk is
  a value); existing rules replaced: 0.
- object lines: 3 (`Type tau ::= tau susp`; the new class `Thunk th ::=
  (atexp, E)`; `Mem`'s codomain gains `Thunk`, the one changed line of
  Figure 13); metavars lines: 1.
- defines touched: 1 (`susp : TyName`, new); 0 of the Core's, with a clause
  added to 4.7's non-expansive by reading (4.7.suspension).
- grammar lines: 2 (`$ atexp`, `$ atpat`); reserved words: 2 (`lazy`, `$`).
- derived forms: 8 (`val lazy`, `fun lazy`, `val rec lazy`, `datatype lazy`
  and the four constructor rewrites of a lazy datatype), against the
  headroom's estimate of 2-3: the datatype form and its constructors are
  the surplus.  The parser reads three as productions (`val lazy`, the
  `datbind` form, the `fvalbind` member of `fun lazy`) and rewrites five
  in context (`val rec lazy` and the four constructor forms, marked
  `context`: `docs/spec.md`, `derived`).
- basis entries: 3 (`tyname susp : 1`, static and dynamic `TE0 susp`);
  conventions: 1 line (the exception convention over the pattern
  judgements, `except rule 104` restated); execution: 1 premise kind
  (`fresh a`), 1 tail line (L4, L5); readings: 6 (Lazy.raise, Lazy.equality,
  Lazy.rec, Lazy.order, Lazy.kernel, 4.7.suspension).
- programs: 10 under `tests/spec/ext/lazy/`, with SML/NJ's outputs; all
  ten pass through the oracle (`tests/spec/ext/run-ext.sh`).

**H-applicative (`applicative.rs`)**
- rules added: 3 (54a, 86a, S1); existing rules replaced: 1 (54); the
  dynamic rule 154 gains a case for applicative closures (no change in
  shape, not written).
- object lines: 3 (`FunSig` gains the tag; `Env` gains the component `FE`;
  the new class `FunEnv FE`).
- defines touched: 1 new (`T' [funid, T]`, the deterministic naming) and
  about 6 existing named in the file (`E1 + E2`, `(+)`, `Inter B`, `E |> I`,
  enrichment `E' < E`, instantiation `Sigma >= E'`), each a case for `FE`.
- rules that destructure Env by components: 0 in the slice (rule 86's
  `{strid |-> E}` is unaffected); in the book's Chapter 5, rules 57-63.
- grammar lines: 2; premise kinds: 1 (`function`); readings: 1 (54a.names).
- Surface: `applicative (T)(E, (T') E')` is a constructor word applied to a
  functor signature; `E' {T' := T''}` a postfix substitution; `T' [funid,
  tynames E]` a postfix index.  The loader accepts the three (see
  `spec/sml97/README.md`); the `functor applicative funid ...` form of
  H-rules is written as a `funbind` alternative, since `functor` belongs to
  `fundec`.

**H-effect (`effects.rs`)**
- rules written: 5 (8e, 11e, 12e, 14e replace 8, 11, 12, 14; 15e restates
  15 unchanged to count the edit to `Clos`).
- judgements replaced: 4 (`C |- atexp/exp/match/mrule => tau ! eps`, a
  second output).
- existing rules that would need `! eps` without the convention: 9 (the
  13 texts of core.rs under the four judgements, rules 1-14 less exprow's
  6, minus the 4 replaced); with `convention effect eps : Effect union
  over premises`: 0 edits.
- object lines: 5 (`Effect`, `EffVar`, `Eff` new; `Type` and `TypeScheme`
  changed).
- defines touched: 2 (`Clos`, instantiation: a second kind of bound
  variable); plus the printer and the LaTeX of arrows.
- conventions: 1 new; `equality` lines: 1 (row unification over effects);
  readings: 1 (15e.close).  The dynamic semantics is untouched.
- Surface: `tau ! eps` as a second output and `tau1 -eps-> tau2` as the
  effect arrow are accepted by the loader.
